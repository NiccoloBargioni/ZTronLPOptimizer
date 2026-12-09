# A second reading of STB-03.3, run by mistake beside the first

Opus 5.5 · high; 2026-12-07; read-only (nothing built or run). Started from the session that
was asked for STB-03.4, because the journal still showed the review of STB-03.3 as owed; the
session "STB-03.3 implementation" was running the same review at the same time and recorded it
(`report.md`, journal 12:42:58Z). This file is not a second review in the journal: it keeps what
the second reader found. Its brief listed the three findings of `CheckedDualBoundFindingTests`
and the strong-branching probe as known, so it was not asked for the cause of the 24 of 25.
Condensed from its report; nothing below was verified by a run, and nothing is fixed or tested.

## What both readers found, independently

- **A crossover stopped during its face pass reports a bound of the face problem**
  (`report.md` item 1). The second reader's example, not executed: min x1 + x2, x1 + x2 ≥ 1,
  0 ≤ x ≤ 10, a face that wrongly fixes x1 = 10, a deadline during the face pass: at y = 0 the
  reduced costs (1, 1) meet the lower bounds (10, 0), so the bound is 10 against an optimum of 1.
  The exit by an engine failure during the face pass reaches the same state.
- **At `.optimal` the public bound is still the objective** (`report.md` item 2):
  `Simplex.swift:677-678`, `SimplexEngine.swift:341-342`.
- **The row's test cannot see the change** (`report.md` item 4): it was green before the step;
  `makeEngine(for:)` always sets `given`, so the branch that reads the engine's own scaled `y`
  never runs; no bound changes and no face, so `problemAsGiven()` replaced by `given ?? lp`
  would pass; `presolve: false`, c0 = 0, the dual method only, iteration limits only.
- **Comments that describe the old rule** (`report.md` item 5): also `SimplexEngine.swift:75`
  ("when the final basis is dual feasible") and `NodeLPStrategy.swift:146-148` ("even an
  unfinished probe yields a valid lower bound": it can now be `nil`).
- **The bound is proven on the presolved problem** (`report.md` item 6). The second reader adds
  a mechanism, suspected: presolve adds `c[j]*value` into `c0` with ordinary rounding
  (`PresolveWorkspace.swift:390`, `:624`); c = 0.1 on a column fixed at 3 gives a reduced c0 of
  0.30000000000000004, above the exact 0.3. A presolve-on test against the exact oracle would
  settle it.

## What only the second reader raised

- **Suspected: a bound beside `.unbounded`.** `SimplexEngine.swift:816-817`, read at
  `SimplexEngine.swift:343-345` and `Simplex.swift:679-680`. The step removed the test on
  `dualFeasible`, which gave an unbounded run `nil`; neither `analysis` nor `postsolved` looks
  at the status (`postsolved` clears the bound only for presolve's unbounded column). With exact
  weak duality the function returns `nil` there, so a number can come only from the drop rule of
  STB-03.2. Proposed case, not executed: c = (−1000, 1000 − 1e-5), one row x1 − x2 = 0, x ≥ 0;
  at y = −1000 the second reduced cost is −1e-5, inside the drop limit (1e-7·1000) and outside
  the engine's dual tolerance. `anUnboundedOutcomeCarriesNoBound` (20 problems, both methods)
  found none.

## Checked and found right by the second reader

The sign convention of the engine's `[A −I]` against `dualBound`; the pairing of problem and
multipliers in the same space in `makeEngine`, `engine(on:given:)` and the crossover; the scale
factors in `problemAsGiven`; `trueCost` set once and never perturbed; c0 counted once and the
sense flipped once; the `.failure` branch of `Simplex.resolved` clears the bound; a probe's
bound changes are in the problem its bound is computed on; the shape guard in `makeOutcome`.
