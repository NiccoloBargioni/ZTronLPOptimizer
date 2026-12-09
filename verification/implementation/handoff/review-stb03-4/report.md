# Review of STB-03.4 (the interior point's checked bound)

Opus 5.5 · high, as the row names; 2026-12-07; read-only (nothing built or run). Seven
findings, none fixed, none with a test. The reviewer read the step's own diff,
`InteriorPoint.swift`, `InteriorPoint+StoppedCrossover.swift`, `IPMWorker.swift`,
`Presolve.expandDual`, the scaling, `Simplex.postsolved`, `SimplexEngine.makeOutcome`, the two
tests and the generator. Condensed from its report; the numbering is its own. "Checked" in
brackets is what the session that ran the review read in the code itself afterwards.

**Its conclusion.** No path was found where the reported `bound` passes the optimum, beyond
what was already recorded (the drop rule and the rounding of `CompiledLP.dualBound`, STB-03.1
and STB-03.2). Any y is a valid input by weak duality, so a wrong sign or space of y can only
weaken the bound. What could make it invalid is the sign of the result (`reportedObjective`),
the problem it is computed on, and the constant c0. All three are right in the code, and they
are what the tests barely reach (item 1).

1. **TEST GAP. The tests cannot see the only errors that could make the bound invalid.**
   `Generators.swift` (`constructedSuite`), `CheckedBoundTests.swift`. Confirmed by reading:
   the suite always has c0 = 0 and a maximizing model only at k % 10 == 9, 2 of the 20
   [checked]; `stallPlusAssignment` minimizes with c0 = 0; the test counts neither the bounds of
   maximizing instances nor the instances presolve changed (where it removes nothing,
   `expandDual` is the identity and the reduced problem is the original). Suspected to stay
   green: the bound computed on `pre.reduced`; c0 counted twice or not at all; the flip of
   `reportedObjective` dropped, if the two maximizing instances report no bound at a stop or
   their maximum is negative. Three mutation runs, or two more counts, would settle it.
2. **TEST GAP. Half of the changed paths never run.** `InteriorPoint.swift:248` (`.stopped`:
   no test sets a time limit on a run that does not stall), `:315` (a converged run whose
   crossover is stopped and whose interior point violates the problem), a stop before the first
   iterate, `presolve: false`, `crossover: .none`, a `.noSolution(stoppedBy:)` that comes
   straight from the simplex, the fall-back to the iterate's duals at `:154` inside the
   crossover branches. Confirmed by reading.
3. **SPEC MISMATCH. A stop during set-up answers `.noSolution` with no bound.**
   `InteriorPoint.swift:117-124` (`stoppedInSetUp`, called for a stop in presolve or scaling). A
   stop while the worker is built, milliseconds later, gets y = 0 and the bound of the columns'
   own bounds. Not unsound; it contradicts the row's "Built" text ("for an answer of
   `.noSolution` (… a stop …)") and the comment at `:145-148`. Confirmed by reading [checked:
   `stoppedInSetUp` builds its record without a bound].
4. **WORDING. "A run stopped before its first iterate holds y = 0" is not always true.**
   `InteriorPoint.swift:147-148`. `startingPoint` sets y to a least-squares solution
   (`IPMWorker.swift:596`); a stop at the loop's first `gate.check()` (`:707`) has 0 iterations
   and that y. Zero holds only for a stop before that line or in the worker's init. Confirmed
   [checked].
5. **WORDING. "A bound the simplex proved stays" is now false for the strategy's answer.**
   `InteriorPoint+StoppedCrossover.swift:15-16`. Both callers (`InteriorPoint.swift:237`,
   `:315`) replace `bound` whenever the answer is `.noSolution`. Confirmed [checked].
6. **DESIGN (suspected, not constructed). A valid bound can be lost, and the first source wins,
   not the larger bound.** `InteriorPoint.swift:149-155`. Since STB-03.3 the simplex's own bound
   is a checked bound on the presolved problem, with presolve's tightened bounds; it is valid
   for the original and is now replaced. Proposed case: presolve removes a singleton row that
   gave a free column its bound; under the expanded y the column's reduced cost meets an
   infinite bound in the original, so the crossover's duals give `nil`, and if the iterate's do
   too the answer goes from a bound to none. It follows the row as written. Against it stands
   item 1 of the review of STB-03.3 (the simplex's bound can be a face's).
7. **WORDING. The new doc comment of `checkedBound` says any y gives "a valid bound or none
   (weak duality)".** `InteriorPoint.swift:333-335`. Stated without condition, where the
   recorded findings of STB-03.1 and STB-03.2 (the rounding, the dropped multipliers) say
   otherwise. Confirmed [checked: the sentence is there].

Checked and found right by the reviewer: `IPMOutcome.y` at every exit of the worker is the
presolved problem's row multipliers, unscaled, in the minimization form, one per row (zeros of
the right length for a stop while the worker is built); the signs of the standard form;
`expandDual` returns a vector of the original's length, the identity with presolve off, and its
default mode is the one for a dual point; the crossover's public `dual` is the flipped expanded
y and `stoppedBound` undoes the flip, reading the simplex's record before
`answer(forCrossover:)` strips it; both `.feasible(stoppedBy:)` and the simplex's own
`.noSolution(stoppedBy:)` reach the replacement; `original` keeps c0 and it is added once; the
result is flipped for a model that maximizes; of every `return` of `solve` only the iteration
limit, `.stopped` and the two `.noSolution` answers after a crossover gained a bound, every
other status is as it was; presolve's unbounded column gives `nil` (its cost meets an infinite
bound), except a cost small enough for the drop rule of STB-03.2, an instance of that recorded
finding; the counts of the recorded runs (0, then 31 of 43) match the row.

## After the review (2026-12-08)

At the owner's word ("close test gaps on Opus 5.5 extra effort sub-agent, and correct
documentation findings"). No line of the solver's code changed.

- Items 3, 4, 5, 7: corrected in the comments and in the row's "Built" text. Item 3 was taken as
  documentation: a stop in presolve or scaling has no bound, and the text now says so.
- Items 1, 2: closed by eight tests in `Tests/ZTronLPInteriorPointTests/CheckedBoundTests+Gaps.swift`
  (suite `CheckedBoundTests`, all green) and by mutation runs in a copy of the package
  (`../redgreen-stb03/stb03.4-review-mutants.py`, `.tsv`, green run in
  `../redgreen-stb03/stb03.4-review-gaps-run.txt`). The three errors of item 1 as six changed
  versions of the code each pass the step's two tests and fail the new ones.
- Item 6: open.
- New, item 8, open: the branch of `stoppedBound` that reads the crossover's duals never runs,
  since the record of a stopped simplex has none (`SimplexEngine.swift`, `hasDualPoint`;
  `Simplex.postsolved`). The bound through a stopped crossover is the iterate's in every case.
  The sentence of "Checked and found right" above about the crossover's public `dual` holds for
  an optimal crossover only. Shown by the seventh mutant, which passes every test, and by the
  counts of `aStopInTheFinishingSimplexFallsBackToTheIteratesDuals` (0 of 9).

- Item 8, decided by the owner the same day: "Keep the iterate's". The row, the comments and
  the tests' comments now say the bound is the interior iterate's in every case, and
  `aStopInTheFinishingSimplexFallsBackToTheIteratesDuals` asserts it at every stop in the
  finishing simplex. The lines of `stoppedBound` that would take a crossover's duals first are
  still in the code and never run. Item 6 is narrowed to its first half (the simplex's bound on
  the presolved problem is replaced; a bound can be lost); "the first source wins" is settled.

The full account is in `NOTES.md`, "After the review of STB-03.4".
