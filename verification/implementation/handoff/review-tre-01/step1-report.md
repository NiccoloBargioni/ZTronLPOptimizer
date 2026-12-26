# Review of step TRE-01.1 (`SearchOptions`, `BranchAndBound.search`)

Reviewer: claude-opus-5-6. Tree: `MINE/tree` (after step 6). Tests:
`Tests/ZTronLPBranchAndBoundTests/ReviewTRE01Step1Tests.swift`; output `MINE/review.log`.

**With the option off I found nothing that changes.** The step does what its row says.

## Findings

### 1. High (option on): behind an unbounded root the inherited option loses `.unbounded` answers
`BranchAndBound.swift` 965-969 (`feasibilitySearch`, `var strategy = self`) and the answer table in
`runSearch`. The search for a point carries `search` along (documented; the author lists it as
not run). With `nodePropagation` that inner search can end `.numericalFailure`, and the model
then answers `.infeasibleOrUnbounded` where the search without the option proves `.unbounded`.
The only warning is "the LP relaxation is unbounded": the failure is not reported at all.

- Ran: 200 generated mixed models with an unbounded relaxation, node limit 300. Without the
  option 137 `.unbounded`, 62 `.infeasible`, 1 undecided. With it 4 of the 137 are lost (seeds
  31, 41, 104, 162); the 62 stay; the undecided one (seed 16) becomes `.unbounded`. No answer
  turns into its opposite.
- The inner searches of the four, run by hand, end with F1's message ("a node LP solution is
  integral within the integrality tolerance, but its integral point violates the problem ...").
- **The cause is F1's**: with the bounds of continuous columns kept from the node LPs at the
  engine, 0 of the 137 are lost. Only the place and the visible effect are new.
- Smallest repair: F1's (drop the continuous half of step 6). Handing the inner search
  `search: .none` would also hide it, but gives up the decisions propagation makes there.
- Test: `anUnboundedModelStaysUnboundedWithPropagation` (4 seeds, 4 issues).

### 2. Medium (a false sentence in a public doc)
`BranchAndBound.swift` 97-99, `SearchOptions.nodePropagation`: the global bounds are tightened "by
reduced-cost fixing at every improving incumbent". Not in a search with cuts: after a finished
round `runSearch` sets `rootCheckedBound = nil` for an engine whose state is a `Basis`, and
`TreeSearch.rootFixings(below:)` then returns nothing at every incumbent; the same for an engine
without a `dualBound`. Skipping is right (N5); the sentence is wrong. Read, not run.
Repair: "at an improving incumbent, where the root LP has a checked bound of its own (not after
a round of cuts)". Test: `theDocOfNodePropagationPromisesAFixingAtEveryIncumbent`.

### 3. Medium by the brief's scale, harmless (a stale name in an internal doc)
`Cuts/CutLoop.swift` 50: `resolveBudget` gives `BranchAndBound.search` as the place of the node
budget. The step renamed that method to `runSearch`; the name is now the options property.
Repair: `BranchAndBound.runSearch`. Test: `theCutLoopStillNamesTheRenamedMethod`.
The same stale name stands in comments of five test files (no test of mine):
`BranchAndBoundTests+Cuts.swift` 1, `ReducedSearchTests.swift` 255, `ReviewCUT23Tests.swift` 257,
`ReviewMPR02Step3Tests.swift` 75, 76, 133, `ReviewMPR02Step5Tests.swift` 129, 146.

## Checked and found sound

- **Option off, against recorded numbers (ran).** The tree holds a test from group UNB-01,
  `answersBehindARootThatIsNotUnboundedAreThoseFromBeforeTheGroup`: 111 answers and event lists,
  hashed to the bit on a build older than this group (primal; dual with `.reduce`; default cuts;
  4 threads; all deterministic). It passes here, and in the author's logs before and after the
  group. The author's report does not use it; it is stronger evidence than the names.
- **Option off, `.none` against the argument left out (ran).** 22 models, four configurations in
  turn, everything but the clock equal: `noneIsTheArgumentLeftOut`. This shows only that the
  default is `.none`; it cannot show that `.none` is the old search.
- **Option off, by reading** all four source files of `group.diff`. Every new decision is behind
  a flag: `runSearch` (`self.search.nodePropagation`, before `propagateRoot`), `solveAndExpand` and
  `offer` (`options.nodePropagation`). Not behind a flag, and why each is harmless:
  - `SearchTree.globalLower/globalUpper` start as `lp.xl/xu` (array references); `globalVersion`,
    `globalCutoff`: read only by `globalBounds(ifNewerThan:)` and `tightenGlobal`, which only
    flagged code calls. The new write to `prunedBound` is in `tightenGlobal(_:below:)`.
  - `rootCheckedBound` / `NodeState.checkedBound`: written, read only by `rootFixings`; not in
    `approximateBytes`, so the memory budget decides as before.
  - `solveAndExpand` makes two local copies of the change list (`changes`, `lpChanges`): equal.
  - `closedByPropagation` stays false, `nodesClosedByPropagation` 0 (one new public field).
  - `WorkerScratch` has three idle fields.
- **Call sites.** Both initializers take `search:` just before `gap:`, defaulted. All arguments are
  labelled, nothing uses `BranchAndBound.init` as a function value, the package and its tests
  compile. The separate package `Scripts/miplib` was read, not built: its calls name only
  `engine:`, `cuts:`, `boundTighteningTolerance:`.
- **The type.** Public, `Sendable`, `Hashable`, four independent flags, all false in `.none`. My file
  imports the module without `@testable`, so compiling it shows a client can use all of it.
- **Flags of later groups.** `dualProofs`, `restarts`, `symmetry` are read nowhere; each doc says so.
  Also nothing beside `nodePropagation`: `theFlagsWithoutCodeChangeNothingBesidePropagation`.
- **Who can switch it on.** `Automatic` (`Automatic.swift` 110) and the runner build the search without
  the parameter. `Automatic.adding` drops the new counter, which is always 0 there today.
- **Copies.** The only copy of the strategy is `feasibilitySearch`; it does carry the option:
  `theSearchBehindAnUnboundedRootHasTheOptions`. The reduced search is not a copy.

## Readings and tests of the step
The step took no reading that differs from its row. "Every existing call site compiles
unchanged" is met by the build. `searchOptionsDefaultToOff` meets the "done when".

Mutants (both ran, together in one build; each was killed by its own test of mine, and the
27 tests of `NodePropagationTests` passed with both in place):
- `init` stores `dualProofs` in `restarts` and the reverse: killed by `eachFlagIsStoredUnderItsOwnName`.
- `feasibilitySearch` sets the options to `.none`: killed by `theSearchBehindAnUnboundedRootHasTheOptions`.

`BranchAndBound.swift` was put back; the four source files `cmp` equal to `MINE/scratch` and to
kit TRE-01.6.

## Not this step's
- README 313 lists the initializer's parameters without `search:`; it already lacked `cuts:` and
  `presolve:`.
- For step 6: finding 1 is one more place where F1 shows.

## Not checked
- No "before" build of my own; the 111 recorded answers are deterministic runs without the
  presolve rule `.integerRows`. A search with several workers and the option off: read only.
- A release build, the corpus, `Scripts/miplib` as a build, the cost of the idle new state.
- Finding 1 with the dual simplex, the interior point or cuts; how often it occurs on real models.
- With `presolve: .reduce` my 200 models never reach the inner search (152 undecided and 48
  infeasible, the same with and without the option), so that path is unexercised.

## The test file
8 tests: 3 red (6 issues; one test has 4 cases), 5 green. 6.6 s of test time in the logged run,
on a loaded machine. A run without a build, start of the test tool included: 4.7 s of tests, 9.7 s of CPU, 9.8 s of wall time (`MINE/scratch/quiet.log`).
