# Brief: group SPX-01 (a dual loop without allocation or sorting), steps 1 to 7

You are the author of seven steps (SPX-01.1 to SPX-01.7, all "Fable 5.2 · xhigh") of a
Swift 6 LP/MILP solver package. The group changes HOW the simplex loops work, not WHAT
they compute: after step 2 pins the pivot sequence on the 13 netlib instances, every
later step must leave it bit for bit. **State your exact model id in the first line of
your final message.**

## Where you work, and the rules

- S = `/private/tmp/claude-501/s/149215044765/scratchpad/spx01`. The package is
  PKG = `/private/tmp/claude-501/s/642156962994/scratchpad/spx/pkg` (the repository's
  simplex sources as of now, with a warm debug build and `.corpora` linked in: the netlib
  instances are read from there as the tests of `HotStartTests` read them). `S/base` is
  the copy the kit script compares with: do not touch it. Other agents build other
  copies: a build that is slow by the machine's load is noted with its seconds and does
  not count against a step's clock.
- **Write only under `PKG/Sources`, `PKG/Tests`, `S/logs` and `S/authors`** (nothing in
  `/tmp`; scratch probes go to `S/authors/scratch/`). Never write into
  `/Users/admin/Documents/ZTronLPOptimizer` (read it freely: `SPECIFICATION-v0.2.md`:
  design §5.10 "The dual loop around the solves", §5.11; the rows in §12 under
  "##### SPX-01", also in `S/rows.md` with SPX-02 so that you see what reads your buffers
  next; `verification/implementation/NOTES.md` on the simplex engine). No git command
  that changes anything. No downloads. Do not call `lean`, `lake` or `elan`.
- **Read first:** `S/authors/review-spx04-steps6to9.md` (the review of the steps that
  last changed these loops: what `.onKeptFactors` and `.afterRefactoring` are, the lines
  of the conclusions, its finding 2 on `repairBasis`, the mutants still open). The code:
  `Sources/ZTronLPSimplex/SimplexEngine+Dual.swift` (774 lines: `rejectedRows` at 416,
  the branch `iterationsSinceResidualCheck >= 50` at 453, `struct Candidate` at 523,
  `candidates.sort { $0.ratio < $1.ratio }` at 584, `flips` at 589, the small-pivot line
  at 699), `SimplexEngine+Primal.swift` (981 lines: `exchange` at 526, the same branch at
  756, the small-pivot line at 934), `SimplexEngine.swift` (1,018 lines),
  `Simplex.swift` (`makeEngine(for:context:)` at 172).
- **One kit per step:** right after a step is green run
  `zsh /private/tmp/claude-501/s/149215044765/scratchpad/tools/snap.sh /private/tmp/claude-501/s/149215044765/scratchpad/spx01 /private/tmp/claude-501/s/642156962994/scratchpad/spx/pkg SPX-01.k`.
  Finish a step before you start the next. A kit is made only on a green tree (do not
  chain the kit command after the test run with `;`).
- **A step is a 5-minute package; 8 minutes is a hard stop**, counted from the first file
  you write for the step to its kit (read and plan before the clock; builds and test
  runs count unless slow by the machine's load: then say the seconds; the whole-target
  runs below never count). If a step is not green at 8 minutes: stop, make no kit for
  it, report. Note the clock at each step's start and end.
- **Test first, seen red, then green.** Each step's tests are written first and run
  against a stub that compiles; keep the output (`S/logs/SPX-01.k-red.log`), then the
  code, then green (`-green.log`). A test green before the code is a confirmation: say so
  by name (the pinned test of step 2 is by its nature green when first run with pasted
  literals: make it red once with one wrong literal per method, keep that output, then
  paste the right ones). Do not use `#require` where a test has to be seen red in full.
- The files are the rows': `Sources/ZTronLPSimplex/SimplexEngine+Dual.swift`,
  `SimplexEngine.swift`, `SimplexEngine+Primal.swift`,
  `Tests/ZTronLPSimplexTests/DualLoopTests.swift` (new, suite `DualLoopTests`). A
  constant stands only in `Sources/ZTronLPSimplex/Constants.swift` (lint rule D14: the
  1e-7 of the small pivot and the 50 are there or go there). Command:
  `cd PKG && swift test --filter ZTronLPSimplexTests.DualLoopTests`; at each kit that
  filter passes in full; the pinned test is run TWICE in a row at each kit from step 2
  on (two logs).
- **Before step 1** run, once each, `--filter ZTronLPSimplexTests`, `--filter
  ZTronLPBranchAndBoundTests` and `--filter ZTronLPOptimizerTests` (logs
  `S/logs/simplex-before.log`, `bb-before.log`, `optimizer-before.log`) and list the
  failing names of each with
  `zsh /private/tmp/claude-501/s/894850763072/scratchpad/pre22/names.sh <log>` into
  `S/logs/<target>-names-before.txt` (names in them fail on purpose: findings of earlier
  groups kept red; a few read a clock and move under load: rerun such a name alone
  before you count it).
- **Step 1 is the only step that may change a pivot** (it makes the order of ties
  explicit: see below). **After step 1 run the three targets again** (`-after1`) and
  compare by name. A name that is new: (a) a test that pins a COUNT, a HASH or the last
  bits of a value (iterations, factorizations, a fingerprint, an objective beyond 1e-9
  relative) with the same status and the same objective to 1e-9 relative: the record is
  read again: the old value stays in a comment above the new one, the test is listed in
  the report with both values; (b) a status that changes, an objective that moves by
  more than 1e-9 relative, a test that now does not end: **stop, make no kit for step
  1, report with the model**; that is the owner's to see. Say how many pivots of the 26
  netlib runs changed with step 1 (hash before and after: add the hash first, with the
  order as it is today, measure, then make the order explicit).
- **Steps 3 to 7 change no pivot:** the pinned test passes at each kit, and after step 5,
  after step 6 and after step 7 the three targets have the same failing names as after
  step 1 (`-after5`, `-after6`, `-after7`). Step 6 changes WHEN a residual check runs
  (not every 50 iterations any more): if that moves a record of kind (a), the same rule;
  if it moves the pinned hashes, the row's "passes" is not met: stop and report (do not
  re-pin: the row says the sequence is pinned across the group).
- Lint: `cd PKG && bash Scripts/lint.sh . 2>&1 | grep "^lint:"`: nothing new in your files.
- Each of steps 1 to 6 is reviewed alone afterwards ("Opus 5.5 · high, this step") from
  its kit, and the group by a fresh reviewer: make each kit a state that stands by
  itself (compiles, the suite green), and say in the report what each step does NOT yet
  do.
- **A defect you notice in code that is not your step's:** finish and snap your step, then
  one bare failing test in `Tests/ZTronLPSimplexTests/DualLoopFindingTests.swift` (suite
  `DualLoopFindingTests`; after the last kit), its red output in `S/logs`, named in the
  report, no repair. The same for a finding about your own steps that you do not repair
  (a row's claim that is false).
- No sub-agent, no review, no mutation run; no background job left.
- After each kit append that step's section to `S/authors/report-spx01.md`, so a stop loses
  nothing. **Your final message is at most 50 lines**: model id, open choices first, then
  per step one or two lines (clock, tests red/green, what was built), findings, the
  names against before, what you did not check. Everything longer is in the report file.

## Points the rows leave open (build the nearest reading, list each as an open choice)

- Row 1: "Make today's order explicit": today `candidates.sort { $0.ratio < $1.ratio }`
  leaves candidates of EQUAL ratio in whatever order the sort gives (not stable, but the
  same on every run). The row's order is (ratio, column). Measure before you change:
  with the hash in place and the sort as it is, the 26 hashes; then (ratio, column): how
  many of the 26 change, and which tests of the three targets move. "The Harris pass
  breaks ties by larger magnitude, then smaller ratio, then lower column": read what the
  pass does today and say exactly what was implicit (which comparison decided a tie
  before: the loop order over the sorted candidates?), so that the unordered scan of
  step 5 can reproduce it without a sorted array. `pivotTraceHash: UInt64` (package
  access), "folded with (q, p) in `exchange`": which fold (say the function: it must
  depend on the ORDER of the pivots, not only on their set: test that two sequences with
  the same pivots in another order give different hashes); is it reset by
  `makeEngine`, by `run`, by a hot start (the node LPs of branch and bound reuse an
  engine: say what the hash then covers); `exchange` is called by both methods and by
  crossover: say which calls fold. Bound flips of the long step make no pivot: are they
  in the hash (the row says (q, p): no; then a change in the flip sequence that leads to
  the same pivots is not seen: say so, and add the count of flips to the fold as an open
  choice if you think the pin should see it).
- Row 2: `perturbation: .onStall` and `factorization: .denseLU` are fixed by the row so
  that later defaults cannot move the pin; also name the conclusion
  (`.onKeptFactors` is the default since SPX-04.7: pin with the default AND say so in
  the test's comment, or pin both conclusions: 52 literals: an open choice; the row says
  26). Presolve and scaling: the row drives `makeEngine(for:context:)` and `run`
  directly: say what the engine then sees (the compiled LP as read, scaled by the
  engine's own scaling or not). Debug and release must give the same hashes (floating
  point is the same; say that you ran both or only debug). "Passes twice in a row": two
  processes.
- Row 3: `struct DualCandidate` at file scope, `candidateBuffer`, `flipBuffer` with
  `removeAll(keepingCapacity: true)`; `rejectedRows` as a flag array plus `rejectedList`,
  cleared by walking the list (today two places clear all m flags: lines 502 and 695).
  `theCandidateBufferIsReused`: "its capacity does not change between iteration 100 and
  the end on the largest netlib instance": name the instance and its iteration count;
  how does a test read the capacity at iteration 100 (a package hook, an iteration limit
  and a second run: say; no test-only code path in the loop that costs time). A hot
  start (branch and bound) reuses the engine: the buffers survive: say what resets them.
- Row 4: the heap over `candidateBuffer` ordered by (ratio, column):
  `heapifyCandidates()`, `popMinCandidate()`; "1,000 random candidates with repeated
  ratios come out in the order the sort of SPX-01.1 gives": also NaN and infinite ratios
  cannot occur? Say what the loop guarantees and what the heap does if they do (a NaN
  breaks any ordering: precondition, or filtered before).
- Row 5: "the long step pops from the heap while its flip condition holds and more than
  one candidate remains; the Harris two-pass scans what is left unordered with the tie
  rule of SPX-01.1": the scan must choose exactly the candidate the sorted version
  chose: this is where the pin earns its keep; if the pin fails here the defect is in
  the tie rule as you wrote it down in step 1: go back to what the old code did, do not
  change the pin.
- Row 6: "delete the branch on `iterationsSinceResidualCheck >= 50` in `runDual`; a pivot
  below 1e-7 sets `residualCheckDue`, served at the top of the next iteration; the check
  after `refactorize()` stays": the counter is also written in `SimplexEngine+Crossover.swift`
  (228), `SimplexEngine+Driver.swift` (861) and `SimplexEngine.swift` (597, 757): say
  what becomes of each. Without the periodic check a drift between two factorizations is
  seen later: the review above measured the conclusions on kept factors: say whether the
  conclusion's own check still runs before an answer (it must), and count on the 13
  netlib instances the residual checks before and after the step.
  `aSmallPivotStillTriggersTheResidualCheck`: "counts one check after a 1e-8 pivot": how
  the test makes a 1e-8 pivot (a hand-built LP) and reads the count (a package counter).
- Row 7: the primal loop: every array created inside its iteration loop becomes an
  engine-owned buffer cleared by count (list them with their lines in the report); "the
  same residual-check rule" (line 756 and 934); "no pricing or ratio-test change": the
  pin for `.primal` is the proof.
- Not asked and not to be built: any change of pricing, of the ratio test's tolerances,
  of `repairBasis` (finding 2 of the review above stays a failing test), of the bound
  comparison (its finding 1).
