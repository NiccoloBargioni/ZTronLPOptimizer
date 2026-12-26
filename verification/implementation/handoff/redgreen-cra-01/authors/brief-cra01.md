# Brief: group CRA-01 (a penalty crash for the primal simplex: the sweeps), steps 1 to 6

You are the author of six steps (CRA-01.1 to CRA-01.6, all "Fable 5.2 · high") of a Swift 6
LP/MILP solver package. The group builds an internal type, `PenaltyCrash`, that makes a
few cheap coordinate sweeps on an augmented Lagrangian of an LP (design §5.15) and
returns a point; a later group (CRA-02) hands that point to the primal simplex. This
group connects it to nothing. Step 7 (a test-only step) is another agent's.

## Where you work, and the rules

- S = `/private/tmp/claude-501/s/642156962994/scratchpad/cra01`. The package is
  PKG = `S/pkg` (its `Sources` and `Tests` are the repository's as of now; built in debug;
  a copy of your own: other agents build other copies at the same time, so a build can
  be slower than usual; note it, it does not count against a step's clock). `S/base` is
  the copy `snap.sh` compares with: do not touch it.
- **Write only under `PKG/Sources`, `PKG/Tests`, `S/logs` and `S/authors`** (nothing in
  `/tmp`; scratch probes go to `S/authors/scratch/`). Never write into
  `/Users/admin/Documents/ZTronLPOptimizer` (read it freely: the specification is
  `SPECIFICATION-v0.2.md` there; design §5.15; the rows in §12 under "##### CRA-01", and
  read the rows of CRA-02 so that what you build is what it will use, without building
  any of it). No git command that changes anything. No downloads. Do not call `lean`,
  `lake` or `elan`.
- **One kit per step:** right after a step is green run `zsh S/snap.sh CRA-01.k`. Finish a
  step before you start the next.
- **A step is a 5-minute package; 8 minutes is a hard stop**, counted from the first file
  you write for the step to its kit (read and plan before the clock). If a step is not
  green at 8 minutes: stop, make no kit for it, report. Note the clock at each step's
  start and end.
- **Test first, seen red, then green.** Each step's tests are written first and run
  against a stub that compiles; keep the output (`S/logs/CRA-01.k-red.log`), then the code,
  then green (`-green.log`). A test green before the code is a confirmation: say so by
  name. Do not use `#require` where a test has to be seen red in full.
- The files are the rows': `Sources/ZTronLPSimplex/PenaltyCrash.swift` (new) and
  `Tests/ZTronLPSimplexTests/PenaltyCrashTests.swift` (new, suite `PenaltyCrashTests`).
  Command: `cd PKG && swift test --filter ZTronLPSimplexTests.PenaltyCrashTests`; at each
  kit that filter passes in full. The whole Simplex target is slow (netlib): do not run
  it; instead `swift build --build-tests` must be clean and the filter green.
- Lint: `cd PKG && bash Scripts/lint.sh . 2>&1 | grep "^lint:"`: nothing new in your files.
  Rule D14: a numeric literal as a tuning constant may stand only in a file named
  `Constants.swift` (`Sources/ZTronLPSimplex/Constants.swift`; tests are exempt): the
  rounds (6), the sweeps per round (5), the factor 10 of μ, the allowance 1e-12 of row 4
  go there, each with a comment saying where it comes from (§5.15: chosen here, judged
  by G7's measurement alone; HiGHS's crash of this kind, the "Idiot" crash it takes from
  Clp, was not read: say nothing about what HiGHS does).
- **Nothing existing changes:** no other source file is touched except `Constants.swift`;
  the type is internal and no engine calls it.
- **A mathematical claim that is not a standard theorem and is not proved in a Lean file of
  `verification/lean/` is not built on.** The group's proofs are in
  `S/lean/PenaltyCrash.lean` (compiled; report: `S/lean/REPORT.md`, **read it first**; the
  section "What the proofs settle" at the end of this brief says what they mean for the
  code).
- **A defect you notice in code that is not your step's:** finish and snap your step, then
  one bare failing test in `Tests/ZTronLPSimplexTests/PenaltyCrashFindingTests.swift`
  (suite `PenaltyCrashFindingTests`), its red output in `S/logs`, named in the report, no
  repair.
- No sub-agent, no review, no mutation run; no background job left.
- After each kit append that step's section to `S/authors/report-cra01.md`, so a stop
  loses nothing. **Your final message is at most 50 lines**: open choices first, then per
  step one or two lines (clock, tests red/green, what was built), findings, what you did
  not check. Everything longer is in the report file.

## The rows (read them in the specification; the points below are what they do not say)

- **Row 1.** "Costs in minimization form": read how `CompiledLP` holds a maximization
  (is `c` already in minimization form? is there a sense flag?) and say which it is. "Each
  column at its bound nearer zero, 0 when free": say what you give a column with one
  infinite bound (its finite bound), with 0 strictly inside two finite bounds (the
  nearer bound, not 0: the letter), on a tie (which), with an infinite bound and 0
  outside. `activity = lp.rowActivity(x)` exactly (the test compares exactly).
- **Row 2.** `residual` on a row with an infinite end; a row with `rl == ru`. `value()`
  "with compensated sums": the package's own (`twoSum` in
  `Sources/ZTronLPNumerics/DoubleDouble.swift`, `Kernels`): use them, do not write a
  third.
- **Row 3.** "Over the column's rows with `r_i ≠ 0`": H = 0 then means no violated row in
  the column (or an empty column). "To the finite bound the sign of `c_j` prefers, else
  0": the step is then `bound − x_j`; "else 0" is a step of 0 (the column stays), as the
  row's test says ("a free column with H = 0 stays"); `c_j = 0`: stays. Say what a
  column with `c_j > 0` and an infinite lower bound does (stays).
- **Row 4.** The change of h is summed along the column (the rows of the column and the
  cost term), not by calling `value()` (that would be O(nnz) per move): say how you sum
  it and what the test compares it with. "If h rose by more than `1e-12·(1 + abs(h))`":
  h is the value before the move; you need it without an O(nnz) pass: keep a running
  value (compensated) or compare the change alone with the allowance computed from a
  running value: say which, and test that the running value stays equal to `value()` to
  1e-9 relative over the 2,000 moves. **`work` counts entries**: the rows of §5.15 want
  "about 30·nnz when no move is undone and 120·nnz at most" and row 5 "at least nnz and
  at most 4·nnz" per sweep: so a move counts the passes that change the activity (apply;
  undo; apply half; undo: 1 when kept, 4 at most), and the pass that only reads the
  column for g and H must then either be the same pass or not be counted. Build it so
  that the row's bounds hold as worded, say exactly what is counted, and say what the
  real number of column passes is.
- **Row 5.** `gate.check()` once per sweep, before any move; read `WorkGate`
  (`Sources/ZTronLPNumerics/WorkGate.swift`) for how a test sets its stop flag.
- **Row 6.** "The final `mu` is the first times 1e-6": six divisions by 10 in doubles are
  not exactly that: the test compares within a relative tolerance and says so. The
  multiplier update uses the residuals at the end of the round and the μ of the round.
  The returned `x` is inside the box (a test).
- Determinism (step 7 will test it bit for bit): no dictionary or set iteration, no
  randomness, no dependence on the thread count.

## What the proofs settle

(`verification/lean/PenaltyCrash.lean`, 667 lines, nothing refuted.)

- **P1.** The residual as the rows word it; the row's own example (range [1, 3]; −1, 0, 0,
  2). An infinite end never gives a residual on its side.
- **P2, P3.** While every row of the column stays on its side (violated the same way, or
  inside), the change of h along column j by t is exactly `g·t + H·t²/2` with the row's g
  and H (sums over the rows violated at the start). `−g/H` minimizes that model
  (value −g²/(2H)); every t between 0 and −g/H (a clipped step, the half step) gives a
  change ≤ 0. With H = 0 and no violated row g = c_j, and a move against the sign of c_j
  does not raise the model.
- **P4.** The clipped move keeps the column in its box, has the sign of the step or is 0,
  and is no longer than it.
- **P5, where the model stops: build on the measurement, not on the model.** h is not
  convex along a column when a multiplier is not 0, and the model sees only the rows
  violated at the start. Three proved examples where the step RAISES h: (a) c = −1, x in
  [0, 10], the row x ≤ 1, μ = 1, λ = 0: the H = 0 move to the upper bound takes h from 0
  to 30.5; (b) the same model: the half step gives 3, so "half once, then drop" leaves
  the column at 0 although x = 1 would give −1 (the rule's own limit: it is the rows'
  rule, build it as it is; use (a) and (b) as tests of the undo and of the drop);
  (c) a Newton step with H > 0 that raises h because a violated row crosses its range
  (row 0 ≤ x ≤ 1, x = 2, λ = 10, μ = 1, c = −8: g = 3, H = 1, step −3, h from 10.5 to
  14.5) or because a row that held leaves its range (rows x ≥ 0 and 2x ≤ −2 at x = −1:
  h from 0.5 to 2). **So "h never rises" holds only because a move is measured and
  undone**: the measured change must be the true change of h (every row of the column,
  whichever side it ends on, and the cost term), not the model's. With the allowance of
  row 4 (accept when h rose by no more than 1e-12·(1 + |h|)), k accepted moves can raise
  h by at most k·1e-12·(1 + B) when |h| ≤ B: row 4's test bound (1e-9 relative) and row
  6's "does not rise from sweep to sweep" must leave room for that: say what you compare
  with what.
- **P6.** After `λ_i += r_i/μ` the sweep's g at the old (λ, μ) is the reduced cost at the
  new multipliers over the violated rows only; a row inside its range keeps its
  multiplier. Six divisions by 10 give μ·10⁻⁶ exactly in rationals and not exactly in
  doubles: compare within a relative tolerance.
- **P7.** The start is in the box whenever l ≤ u. As §5.15 words it, a column with 0
  strictly inside two finite bounds starts at the nearer bound (the lower on a tie), not
  at 0, and a column with one infinite end starts at its finite end even when 0 is
  inside ([−5, ∞) starts at −5). Build the letter; list it as an open choice (the other
  reading: 0 when 0 is in the box).
- **P8.** Counting the passes that change the activity, a move costs 1 (kept), 3 (undone,
  half kept) or 4 (undone twice): `len ≤ total ≤ 4·len`, 30 to 120 per entry over the
  schedule. If the pass that only reads the column for g and H were counted too the
  bounds would be 2 and 5: the rows' numbers stand only if it is not counted (or is the
  same pass). A column that does not move (step 0) still has to count one pass for row
  5's "at least nnz" to hold: decide and say.
