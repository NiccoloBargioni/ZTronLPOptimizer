
## The repair (one cycle)

`MeasuredAnswer.takeBack` takes back a third thing: a dual on a **basic** row that is flagged and that is **within the dual allowance of every column of the row**. It is set to 0 and each column gets its part of
the reduced cost back (`takeDual`, as for the quotients of singleton rows), only where that makes the worst violation of the row and its columns smaller. So the same point is measured with other multipliers, and holds
with them or does not. Nothing is excused: `duals_taken_off_their_rows`, `what_is_left_on_a_column` in `lean/RoundedRowDuals.lean` (new, 11 theorems with the lemmas; the 6 that are cited, 2 of them refutations, are printed with their axioms; clean with the 4.36.0 binary, only
`propext`, `Classical.choice`, `Quot.sound`).
- The answer of the second solve is asked by the same measure (both engines). Needed in the interior point, whose second solve is scaled: 35 of 106 optimal answers of `Simplex(_, presolve: false)` break the plain measure
  on these models and nodes, none with the rule. In the simplex, whose second solve is not scaled, no such case was seen in 48 answers (one breaks the measure, with the rule too,
  and rightly: basic columns with reduced costs of up to 4 allowances, 116.57 for 118.23 on the root of model 17); it is there so that both answers are asked alike.
- `CompiledLP.leavesUnboundedOpen` asks the same way: such a dual on a side that is not there would have refused a healthy near answer beside an unproved "unbounded". No whole solve was seen to do that; two tests
  hold it.
- The plain measure (without `quotients`) is unchanged, bit for bit: `withoutQuotientsNothingOfTheMeasureChanged` stands.

## Tests

Red with the sources of `base2` (`logs/K-new-red.log`), green with the repair (`logs/K-new-green.log`, `K-node.log`):
- healthy: `CertifiedPostsolveBasicRowTests.aRoundedDualOnABasicRowIsNoViolation(_:)`, `CertifiedPostsolveNodeTests.aNodeWithNearlyParallelRowsKeepsItsOptimum(_:_:)` (five nodes, both methods, exact optima),
  `noRootOfTheHardModelsIsSolvedAgain(_:)` (420 answers), `theSecondSolveOfTheInteriorPointIsTaken(_:)`;
- wrong, still found: `aDualThatIsWorthSomethingToAColumnIsFound(_:)`, `aLooseRowThatIsNotBasicKeepsItsDual()`, `whatTheDualOfALooseRowHidesOnAColumnIsFoundThere()`,
  `aDualThatIsWorthSomethingIsFoundAmongLargeMultipliers(_:)`; both ways: `whatPassesHoldsWithTheMultipliersThatAreZeroOnBasicRows()` (3,000 answers: passes exactly where the answer with zeros holds and no column has
  more than its allowance), `onlyADualThatIsWorthSomethingLeavesUnboundedOpen(_:isOpen:)`.
- `theSecondSolveOfTheInteriorPointIsTaken(_:)` was not run against the old sources. It says in itself that it needs the rule: the plain measure puts the second answer of node 17 beyond ten tolerances.
- Closed with it: the open medium finding `aDuplicateRowsDualFromWithinToleranceIsNoViolation(_:)` (rule P7: the dual comes back on a basic row). Its comment says so now; the test is as it was.

**New and open, low**: `CertifiedPostsolveNodeFindingTests.theSecondSolveIsNoFurtherFromTheOptimumThanTheFirst()`: where a postsolve is really wrong (a planted fault), the second solve of step DEF-01.4 on node 51 answers
196.923 instead of 198.539, because it runs without scaling. §13.1 asks for "without presolve" only. The remedy would be a scaled second solve with §4.2 behind it.

**Seen and not looked into**: the audit of `.presolve` (`Presolve+Audit.swift` 42) measures the reduced answer as it stands, so it is still skipped for an answer with such a dual.

## What the runs show

- `noNodeIsCutOffBelowItsCutoff(_:)`, unedited: red on `base2` (`logs/K-red.log`: 3 issues, 291 s), green with the repair (`logs/K-green.log`; 63 s inside the filter, against 80 s before `REP-final2` and 344 s with it).
- **Search filter of the afternoon** (34 suites, 225 tests, 433 s, `logs/K-filter.log`, `K-filter-names.txt`): 32 red names. Against the 31 from before `REP-final2`: one more, `theReadmeNamesTheFinalCheckAmongTheNumericalFailures()`,
  which reads `README.md`: my tree has an older one, the checkout's names the final check. Against the 33 with it: `noNodeIsCutOffBelowItsCutoff` and `searchesWithAnUnresolvedLeafAgree()` are gone (the second runs two threads;
  nothing of this repair is on its way). Issue by issue the log is the one from before `REP-final2`, times apart; one more test names another line because `NodePropagation.lean` is not in my tree. Both digests are the same.
- The group's suites and the pins (`logs/K-group.log`, 31 red names; `DualLoopTests`, `NetlibSimplexTests`, `ScalingOptimalityTests` passed): every name is one that was accounted for at the end of the first pass, and the new open
  finding; `aDuplicateRowsDualFromWithinToleranceIsNoViolation` is gone.
- Release, final tree (`logs/K-corpus.log`): `supportcase35` is `.unbounded` with both methods and the interior point; `supportcase35IsBounded()` red by decision. The times there (44 s, 39 s) are those of a machine under a load of 300.
- On the 108 solves of the roots of `both8Parallel` and of the nodes (`items/probe3.log`): second solves 40 before (38 on the nodes, 2 on the roots; the other 6 flagged roots
  have a presolve that did nothing, and are not measured), 0 now; the 48 answers of the nodes are within 1e-6 of the exact optimum.

**For the specification** (§13.1, D1), if it is to say what the measure does: "The dual of a basic row is 0; where rounding, or the postsolve of a duplicate row, leaves another number there that is within the dual allowance of
every column of the row, the measure asks the columns with 0 in its place."

The commands of the two corpus suites: they are inside `#if !DEBUG` (`UnboundedRelaxationCorpusTests.swift` 1-73, `MIPLIB2017StabilityTests.swift` 1-321), so a debug build has no such suites. In release:
`swift build -c release --build-tests -Xswiftc -enable-testing`, then `swift test -c release --skip-build -Xswiftc -enable-testing --filter 'UnboundedRelaxationCorpusTests|MIPLIB2017StabilityTests/supportcase35IsBounded'`.

**Whole targets, debug, final tree** (one build, 530 s; `logs/K-InteriorPoint.log`, `K-Core.log`, `K-Simplex.log`, each with its `-names.txt`):
- `ZTronLPSimplexTests`: 892 tests, 90 red names: those of `whole-simplex-after-def01-names.txt` (91) less `aDuplicateRowsDualFromWithinToleranceIsNoViolation`; the issues are the same, file by file and line by line.
  `DualLoopTests`, `NetlibSimplexTests`, `ScalingOptimalityTests` passed.
- `ZTronLPCoreTests`: 1,517 tests, 125 red names, exactly those of `whole-core-after-rep-mpr-names.txt`. (The checkout's later run, `whole-core-after-pre2`, differs by two names that the repair of PRE merged since then made green and by two
  tests that are not in this tree.)
- `ZTronLPInteriorPointTests`: 156 tests, 12 red names. Against the end of my first pass: two more, `theCrossoverEnginesLogReachesTheAnalysis` and `theSolveWithoutPresolveInheritsTheEvents`, findings of the group review of DEF-00 that came
  with the sync and read a source file this repair does not touch; one less, `theCertificateSolveKeepsTheTimeLimitOfTheFirst`, which is **not repaired**: it passed after 3.1 s, and its own comment says that a loaded machine makes it pass.
- `ZTronLPBranchAndBoundTests` was not run whole: the search filter (225 tests), the group's suites and the new tests only.
- Lint: no line names a file of this kit.

My release script stops its build when the two products it needs are linked; three compilers of that build (`ZTronLPCoreTests`, `ZTronLPSimplexTests`, `ZTronLPBranchAndBoundTests`, `-O`) ran on from 21:37 to 22:11 UTC, outside the lock, and took time from
the others. Found at the end and stopped by their ids. Whoever uses `authors/scratch/release-part.sh` again has to stop the build's children too.
