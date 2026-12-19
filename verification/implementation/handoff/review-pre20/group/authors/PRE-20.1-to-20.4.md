# Author of PRE-20.1 to 20.4 (Sonnet 5.5, medium): what it reported

All four steps green in about 2 minutes; one new file, no source change. Lines printed (the
session's run on the checkout gave the same):

- `PRE-20.1 interior point: 60 instances, optimal 60, did not converge warnings 0, second solves without presolve 5`
- `PRE-20.2 objective: 60 instances, largest relative difference 5.5e-15`
- `PRE-20.3 unique optima: 60 instances, largest difference between the engines 4.2e-14, from the known point: interior point 4.0e-14, simplex 3.9e-14, presolve removed something on 60`
- `PRE-20.4 presolve on and off: 60 instances, largest relative difference 1.1e-14, largest violation 1.4e-14, presolve removed something on 60, second solves without presolve 5`
- The whole interior-point target: 117 tests, the six names red that were red before.

How each test was seen red: 20.1 by expecting `.infeasible`; 20.2 by adding 1e-5 to the
interior point's objective; 20.3 by giving it the family's wide instances (all three
assertions failed); 20.4 by moving the point by 1e-3 in every column.

The author's doubts, and what it did not test:
- No release build: the count of 300 (the family, and step 3's instances) was not run by
  the author. The numbers for 300 in the doc comments are the session's.
- The wording of the two reasons for optima that are not unique (step 3's doc comment) is
  from the brief; the second (a proportional copy trading with a source strictly between
  its bounds) was not checked by a probe of the author's.
- "194 of 300 differ" in step 3's doc comment is 300 minus the 106 the session measured.
- The 5 second solves on the 60 are printed, not asserted.
- Helpers beyond the copied builder: `isSecondSolve`, `didNotConverge`,
  `presolveRemovesSomething` (a copy of the simplex target's), `largestDistance`.

# What the session measured before the brief (`logs/session-probes.txt`, debug build)

- The family of 300 (seeds 0 to 311, 12 passed over): `InteriorPoint()` optimal on all, with
  and without presolve; no "did not converge"; 12 second solves; objective against the
  dual simplex to 2.8e-14; on and off to 1.7e-14; violation at most 2.3e-13.
- **Primal values on the family: the two engines agree to 1e-6 on 106 of 300**; each
  equals the generator's known point on 14 of 300. On the family's bases without plants:
  113 of 300 agree, 43 equal the known point. So the optimum is not unique on the family,
  and `ConstructedOptions` has no switch that makes it so.
- Tall bases (30 to 38 rows, 14 to 20 columns), `degenerate` off, 100 seeds. Density 0.2:
  both engines return the known point on 98; with six planted rows the same 98. Density
  0.5: on 100 of 100, and on 100 of 100 with six planted rows (the presolve removes
  something on all). One column kind at a time on those: every kind keeps the known point
  except `duplicateProportional` (density 0.2: the known point on 1 of 100, although the
  two engines agree with each other on 100 of 100; density 0.5: on 9 of 84).
- **The recipe of step 3** (tall, density 0.5, six rows of every kind, twelve columns of
  every kind but `duplicateProportional`), seeds 0 to 299: both engines within 6.4e-14 of
  the known point on all 300; the presolve removes something, with rules beyond v0.1, on
  all 300; `duplicateDominated` could be planted on 238 of the 300, every other kind on
  all.
- The session's choices, not the row's: step 3's instances; the builder copied into the
  test file (the target has no support file).
