
## 10. PROOF

1. *Red before, green after, by the same test.* `aHealthyAnswerIsNotLostToTheSecondSolveOnTwoMorePrograms(s:method:)`: red in
   S/logs/filter-before.log (the sources of S/base), green in S/logs/kit-tests-final.log (the kit). Its file is not edited.
2. *The fix taken out again* (S/logs/mutants/fix-out.log; `Simplex.swift` and `Simplex+UnscaledCheck.swift` as S/base has them, the new file left
   in, so that the tests that call it compile): FIXOUT
3. *Each guard taken out on the real source file* (S/authors/mutants/<name>/, the names in S/authors/mutants/prove-names.zsh, the logs in
   S/logs/mutants/):
MUTANTS
4. *Nothing else moved*: section 6.
5. *The family stays in the suite*: `whatTheFurtherRunsProveIsTheOptimumOnASeededFamily()` (143 places, 133 proved, the worst 1.14e-11 off), and the
   re-read counts of section 4 (1,995 wide planted programs, 1,600 with cancelling terms, 400 with near multiples).
6. After the mutants the kit's files are back in PKG (`cmp`, no difference), built (S/logs/build-last.log) and tested (S/logs/kit-tests-final.log). The
   whole lists were taken on the same sources; after them one comment of `ProvedAnswersTests.swift` was changed, and built and tested again.

Builds: 6 of my own (one over the brief's 5: build 6 is the change of section 3 for seed 1422, which the whole list of build 5 showed), one for
each of the 12 mutants, one of the kit's files after each round of them, and four of a diagnostic beside the finished kit (the points of the new
answers, section 5), each followed by one of the kit alone. All incremental: 4 to 30 s, the first with the new file 79 s.

## 11. Not checked

- The targets Core, Optimizer, CPSAT, the list "pins" and the small ones; release builds; large models (the largest of the netlib fixtures is
  what was run).
- The crossover of the interior point (`InteriorPoint.swift` 686), which calls `secondRun` and can lose an answer in the same way.
- The solves without presolve on the sources of build 6 (they are those of build 5: the change is asked of presolved problems only).
- The proof of a further run is exact mathematics over the rationals; that the doubles of `holdsByTheCheck` bound what they claim is the
  state of the package, not looked at again.

## 12. Text for the specification (not written there by this pass)

To §4.2, after the table of `resolved`: "Where the run without scaling leaves no answer (a numerical failure, or the iteration limit that a solve
has where the caller names none), the scaled problem is solved again: by the solve's method from the basis of the scaled answer at the feasibility
tolerances 1e-9 and 1e-11, by the other method from the start, and by the other method under the other scaling. The first optimum whose point the
checker accepts and whose own duals prove its objective to 1e-6 is the answer. No unproved optimum and no claim of these runs is taken; each has at
most 3 times the iterations of the scaled run, or 500. On a presolved problem an 'unbounded' that no ray proves keeps the step it has."

To §13.17, item 117 part (e): "A presolved solve that still has no answer after every step of its end is made once more without presolve, and an
optimum of that solve is the answer; a claim of it is not."
