# Review of step DEF-01.5 (the fault hook `.flipDual(step:)`)

Reviewer model: claude-opus-5-6. Tests: `Tests/ZTronLPSimplexTests/ReviewDEF01Step5Tests.swift` (copy here);
last run `review.log`; mutants `scratch/mutants.log`, `scratch/mutants2.log`. Command of the last clean run (under the lock):
`swift build --build-tests` (exit 0), then `swift test --skip-build --filter
'ReviewDEF01Step5|DualLoopTests|theHookTurnsOnlyTheDualOfItsStep|aFlippedDualIsRepaired'`: 36 tests, 3 issues, the
three finding tests below; all 26 netlib pins of `DualLoopTests` pass.

## Findings
Critical: none. High: none.

**1, medium (a false sentence, in four places). RAN.** "Step 0 of every instance of the planted family is a fixed
column": `CertifiedPostsolveTests.swift` 368 and 428, `CertifiedPostsolveInteriorPointTests.swift` 15 (step 6's
copy), the author's report line 124 and open choice 4. Measured on the 60 instances: step 0 is a redundant row on
52 and a relaxed row side on 8, never a fixed column. (A redundant row is a step `restoredDualRow` lists: it
restores the dual 0.) The conclusion holds: turning step 0 moves no dual under the default rules.
Test: `stepZeroOfEveryPlantedInstanceIsAFixedColumn`, red: `kinds → ["redundantRow": 52, "relaxedRowSide": 8]`.
Smallest repair: "is a redundant row or a relaxed row side, which leaves the dual 0".

**2, low. RAN.** `aFlippedDualIsRepaired` takes the step that moves the duals most and does not say which rule that
is. Its 30 are 22 free column singletons, 5 singleton rows, 3 forcing rows: no duplicate row, although that rule is in
the default and turns a dual on 3 steps of the family; doubleton equations (not in the default) are in no test of the
step. Test: `theRowsTestTurnsADualOfEveryDefaultRuleThatRestoresOne`, red on `duplicateRow` only. Mutants M1 (the duplicate pair
restores nothing) and M2 (no `wrote` after the negation) leave both of the step's tests green.
The lines themselves are right for both kinds (confirmations below). Smallest repair: take my
`theRemovedRowOfADuplicatePairIsTurned` and `aTurnedDoubletonDualIsReadByTheEarlierStep` into the step's suite.

**3, low. RAN.** A standing finding looks repaired and is not. `aCallerOfTheSimplexCanChooseHowAComputedCostIsReadAsZero`
(PRE-11) passes since this step because it searches the stored properties of `Simplex` for the name
"presolveOptions"; the property (`Simplex.swift` 117) is `package`, so a caller of the engines still cannot set
`zeroCost`. The author reports the change and leaves it to the owner; the list of failing tests, which the sweep will
be decided on, has lost the entry. Test: `aCallerOutsideThePackageCanSetThePresolveOptions` (reads the declaration in
the source; a test inside the package sees `package` and `public` alike), red. Smallest repair: keep this test as the
finding's, or make the choice public (the owner's decision).

## The row against the code
| Clause | |
|---|---|
| `Presolve.Options.postsolveFault: PostsolveFault?` (package) | met |
| `.flipDual(step: Int)` | met |
| negates the dual the step restores, in `expandDuals` | met (`expandDual`; not for a ray, not in the basis expansion; both said in the comment) |
| "with the hook on step 0" | not met as written: the hook is on the step that moves the duals most. It could be met: with `rules: [.freeColumnSingletons]`, step 0 is seen and repaired on 59 of 60 (`theHookOnStepZeroIsRepairedWithFreeColumnSingletonsAlone`) |
| 30 planted instances with a dual postsolve | met, 30 |
| one `.postsolveRepaired` event, `.optimal`, objective to 1e-9 | met |
| duals feasible and complementary | met (all four parts of the measure) |

## Open choice 4
The largest move instead of step 0: keep. It turns three kinds of rule where a literal step 0 needs a special rule set
and then tests one. Correct its reason (finding 1). `expandDuals` = `expandDual`: keep.

## The mathematics: which dual a step restores (read, then RAN)
Singleton row, forcing row, free column singleton, doubleton: the removed row. Duplicate pair: the removed row, which
has a dual only where it supplied the end. Redundant row: 0. The other seven kinds write no dual. All 13 cases of
`Step` are in `restoredDualRow`, without a `default`. The negation is made as the step is left: after the second
formula of a doubleton and after `leave()`, so nothing computes it again, and `wrote` brings the equations that still
wait up to date. A free singleton's dual is written before the walk and negated at its step: steps recorded after it
have read it right, steps recorded before it read it negated, as the comment says. With the hook off the walk does
one comparison of an optional per step; the duals are written by the same statements.

## Sound (green, `ReviewDEF01Step5ConfirmationTests`)
- On 20 instances, every step k, the walk ended at k: the fault negates that one entry exactly and no other.
- Every dual-restoring step of 8 instances, both methods: 98 repaired, 2 where the turned duals are optimal too and
  are returned without an event; every answer holds, with the clean objective.
- Models presolve solves alone (singleton row, minimized and maximized; forcing row; free singleton), both methods.
- A duplicate pair, both suppliers; two chained doubleton equations, −1 turned to 1 and the earlier step's dual 2
  following to 0, by the second formula and, in a second model, as a dual that waits (`doubletons.wrote`).
- The edge: a turned dual 8e-8 off is returned, 1.2e-7 off is repaired (tolerance 1e-7).
- An infeasible model's certificate is the same with the hook on each step; the expanded basis is the same; an
  index no step has turns nothing; no effect with `presolve: false`; `nil` from a stopped run; `.basis` and
  `.incremental` starts are repaired.

## Limits of what the hook shows (not findings)
- The basis stays right, so the second solve starts from an optimal basis: at most 0 pivots over the 98 repairs. The
  hook shows that the repair is started and its answer taken, not that it recovers from a wrong basis.
- Seen in step 3 (documented there): a problem with its own scale factors is not measured, so a turned dual on it
  comes back as `.optimal` (`aProblemWithItsOwnScaleFactorsIsNotMeasured`, factors of 1).

## Mutants (two builds, three mutants in `expandDual` and `restoredDualRow`; the tree was built clean again after each)
| Mutant | The step's own tests | Mine |
|---|---|---|
| M1 `restoredDualRow` is `nil` for a duplicate pair | **survives** | `theRemovedRowOfADuplicatePairIsTurned`, `whichStepsOfTheFamilyTurnADual` red |
| M2 no `doubletons.wrote` after the negation | **survives** | `aTurnedDoubletonDualIsReadByTheEarlierStep` red (2 for 0). My first version of that test missed it, in the first build |
| M3 no `objective` guard: a ray is turned | killed by `theHookTurnsOnlyTheDualOfItsStep` | `theCertificateOfAnInfeasibleModelIsNotTurned` red |

A hook that does nothing turns both of the step's tests red (the author's `DEF-01.5-red.log`; read).

## Not checked
A release build; the interior point's use of the hook (step 6) beyond its comment; the hook with `keepsSnapshots` in
`auditedExpand` (step 8); a time limit that ends the second solve (step 4); the time of the comparison per step; the
whole Simplex target.
