# PRE-11.6: the rule among the default rules

## Read this first
With `.freeColumnSingletons` in `.all`, as the row asks, **the simplex with its default presolve
answers "unbounded" on problems that have an optimum**. No existing test sees it: the four filters
have the same red tests before and after. Measured by a probe outside the suite
(`kits/probe/Pre11SimplexProbe.swift.txt`, both methods):

- smallest example: `min x + t`, `3x + 3t = 6`, x ≤ 5, t free. The objective is 2 at every point.
  `Simplex(method).solve` answers `unbounded` with the ray (−1, 1); with `presolve: false` it answers
  `optimal`, 2.
- the 100 planted instances (known optimum): `unbounded` on 9 (seeds 0, 2, 22, 27, 37, 46, 66, 72, 95).
  The default presolve records a column as improving forever on those 9. `rayCheck` on the problem as
  given refuses all 9 rays (excess 0: the objective does not fall along them).

Cause, in three parts: (1) P6 writes, as the cost of another column of the row, that column's reduced
cost under the row's dual, which is 0 up to rounding for a column that is basic in an optimum
(PRE-11.2's report has the numbers); (2) P4 and rule 4 read the sign of a working cost with no
tolerance and record an infinite bound as "improves forever"; (3) the simplex returns the presolve's
ray without the ray check (finding G2 of the review of PRE-10, open). This step's kit is as the row
asks. I would not apply it before the owner has decided (1): steps 1 to 5 do not depend on it, and
with the rule outside `.all` nothing changes by default.

A test for it, kept out of the suites (it fails with this kit, for both methods):

    // Tests/ZTronLPSimplexTests
    @Test(arguments: [Simplex.Method.dual, .primal])
    func aProblemWhoseObjectiveIsConstantIsNotUnbounded(_ method: Simplex.Method) async throws {
        let inf = Double.infinity
        let a = SparseCSC.fromTriplets(rows: 1, cols: 2, [(row: 0, col: 0, value: 3.0), (row: 0, col: 1, value: 3.0)])
        let lp = CompiledLP(a: a, c: [1, 1], xl: [-inf, -inf], xu: [5, inf], rl: [6], ru: [6])
        let analysis = try await Simplex(method).solve(lp)
        #expect(analysis.status == .optimal && analysis.objectiveValue == 2)
    }

## Built
- `Presolve.swift`: `.freeColumnSingletons` in `Rules.all`; the doc comments of the member, of `.all`,
  of `Mode.boundsOnly`, of `reducePrimal`, and the file header's list of rules. `reducePrimal` and
  `reduceBasis` drop the column and the row since PRE-11.2 (they read `columnOrigin`, `rowOrigin`; the
  step is among the dropped ones in `reduceBasis`): only their comments changed here.
- `PresolveWorkspace.swift`: one doc comment of `record` (what one firing of the rule is). All lines
  changed in that file over the group: that comment (2 lines for 1), the comment of `runPasses`
  (2 lines for 1), and the two lines of the call in `runPasses`.

## Tests
- `aSingletonInAnInequalityRowIsLeftAlone` (the row's): `≤`, `≥` and a range row: P6 alone removes
  nothing, the default rules fire P6 0 times; the same model as an equation is taken by default.
- `freeSingletonsAreInTheDefaultRules`: the set; the default rules fire at least 4 times on each of the
  100 planted instances and remove every planted singleton.

## Before and after (each filter once before the change, once after; lists by `red.py`)
| filter | tests | red before | red after | changed colour |
|---|---|---|---|---|
| ZTronLPCoreTests | 649, then 651 | 27 | 27 | none |
| ZTronLPSimplexTests | 456 | 26 | 26 | none |
| ZTronLPInteriorPointTests | 91 | 2 | 2 | none |
| ZTronLPOptimizerTests | 55 | 0 | 0 | none |

Files: `before-<filter>.log`, `before-<filter>.red.txt`, `after-<filter>.log`, `after-<filter>.red.txt`,
`before-times.txt`, `after-times.txt`. "Before" is the tree after PRE-11.5. The folder
`clone-of-the-untouched-tree` holds the same four runs on a copy made before PRE-11.1 (27 and 26 red
in Core and Simplex, the same names): steps 1 to 5 changed no colour either.

Two tests of `PresolveTests` turned red at the change and were brought up to date:
- `forcingRowsAreInTheDefaultRules`: it writes out the members of `.all`. That is a pin of the set as
  the group before left it, not a promise; P6 was added to the list and to its comment.
- `postsolvedDualsAreOptimalOnConstructedProblems`: seed 72, columns 6, 7 and 10. It asks that the
  known point comes back except at a removed column without cost whose known reduced cost is 0. That
  the known point comes back is not a promise; that the pair is optimal with the known objective is,
  and those expectations pass unchanged. The exemption now also holds for a column with a cost, in a
  run in which P6 fired (the comment says why). On that same seed the presolve records column 6 as
  improving forever; the test does not read `unboundedColumn`.

## Firings in the two invariant suites
- `postsolveInvariantsHoldOnRandomProblems`: 0 on its 60 problems. It does not test the rule; a comment says so.
- `postsolvedDualsAreOptimalOnConstructedProblems`: 4, on 4 of 120 problems (seeds 20, 28, 36, 72); it now asks for more than 0.
- End to end the rule is covered by the planted family: `plantedFreeSingletonsAreRemovedWithTheirRow`,
  `freeSingletonsExpandToSatisfyTheirRow`, `theFreeSingletonDualZeroesItsReducedCost`,
  `freeSingletonsComeBackBasic` (each with the default rules and P6 among its three rule sets) and
  `freeSingletonsAreInTheDefaultRules`. None of them goes through an engine.

## Red and green
`red.log`: the two new tests red before the change. `green.log`: 186 tests pass.
