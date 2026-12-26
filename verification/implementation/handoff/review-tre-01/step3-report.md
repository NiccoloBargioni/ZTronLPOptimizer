# Review of step TRE-01.3 (propagation at the root) — reviewer: claude-opus-5-6

No critical and no high finding. The root propagation cut no admitted point and called no
feasible model infeasible in anything I ran. One medium finding on time, one medium on a
false warning, one low on memory (no test). Three mutants pass the step's tests; three
confirmations now kill them.

Test file: `tree/Tests/ZTronLPBranchAndBoundTests/ReviewTRE01Step3Tests.swift`, 9 tests: 2 red
(one per finding 1, 2), 7 green. Output `review.log`: 1.8 s for the tests (load average about
700); `swift test` with the build of the test file 19 s user + 2 s system. The finding suite
was run three more times: the same two red.

## Findings

**1. Medium. The root propagation sees neither the deadline nor a cancellation (rule L1).**
`BranchAndBound.swift:786-790` (the call) and `:992-1002` (`propagateRoot`: no gate). One call
runs up to 10·nnz of work without a check. Ran it: 1,000 pairs x ≤ 0.99y, y ≤ x in [0, 1000]
(4,000 nonzeros; the bounds creep and the work limit ends the run); an engine hands the
root LP back after the time limit has passed. The search returns 0.009 s after that without the
option and 0.67 to 0.85 s after it with the option (debug; one propagation alone 0.48 to
1.06 s). Optimized code, the propagator alone (a small program linked with the tree's release
objects, `rel/main.swift`, CPU seconds): 0.013 s at 8,000 nonzeros, 0.15 s at 80,000, 1.56 s
at 800,000; L1 allows 50 ms at p99 and 200 ms at most. These are runs that use the whole work
limit; a propagation that converges in one or two passes costs a fraction. The older finding
of the same kind (the root presolve without `stop:`) is graded medium in the specification.
The author lists `propagateNode` as not looking at the gate, not the root.
*Repair:* call `propagate(workLimit:)` in slices (it goes on from where `.limit` left it, with
the same result, by its own documentation) and check the gate between two slices; bounds found
so far stay valid (N8).
*Test:* `thePropagationAtTheRootEndsAtTheDeadline`. It uses a clock, but only as a ratio to one
propagation measured in the same test.

**2. Medium by the brief's rule for false sentences; narrow reach. The warning can blame an
innocent row.** `BranchAndBound.swift:1007-1010`: "row k of the searched problem cannot be
satisfied within the bounds". When a column's own bounds hold no integer,
`LinearPropagator.Result.infeasible(row:)` names the first row stored for that column, whatever
that row says. Ran it: x integer in [0.2, 0.8], y in [0, 1], x + y ≤ 10: the answer
`.infeasible` is right, the warning says row 0 cannot be satisfied, and row 0 holds at every
point of the box. Reached only with `presolveRules` that leave out the integer rounding (with the
default rules the presolve answers first). Read, not run: for a row reached through a chain
"the bounds" are the propagated ones, not the model's, and the sentence does not say so.
Also: the comment at `:783` says the warning "names the row"; with `row == nil` it names none.
*Repair:* "…: row k of the searched problem, or a column in it, cannot be satisfied within the
bounds the propagation derived".
*Test:* `theWarningBlamesNoRowThatHoldsEverywhere`.

**3. Low, no test. The root's propagator keeps an undo trail that nobody undoes.**
`propagateRoot` uses a full `LinearPropagator`; every change saves one `RowActivity.SavedRow`
(64 bytes) for each entry of its column. On the creeping model that is 5 saved rows per
nonzero: the release program's peak resident size was 91 MB at 80,000 nonzeros and 755 MB at
800,000 (the model and the program included). It is freed when `propagateRoot` returns, and the
search's memory budget does not see it. *Repair:* a propagator without a trail, or
propagation in slices with the trail dropped between them. *Why no test:* the propagator is
local to `propagateRoot`, so no count is visible from the test target; the other way, the
process's peak size in a debug run, needs a model of about 80,000 nonzeros to stand clear of
the noise, and one propagation of it took 23 s here.

## The row and the author's readings

- The row's "done when" is met as worded: 3 and 2 before the first node; 0 nodes on a model
  infeasible by activity (with the presolve switched off, as the author says).
- 3a (the rows with the cuts): safe. The tree admits its incumbents on that same problem
  (read), and the reading finds more: seed 106 of my family is closed at the root by a cut row.
- 3b (`.infeasible` unconfirmed): safe within the propagator's promise, which is the incumbent
  rule itself: a point it shuts out could not have become an incumbent. No LP confirms it. In
  the runs of 80 models a setting it never fired under the default presolve rules: the
  presolve had answered before.
- 3c (what the answer reports): bound, gap and point `nil`, 0 nodes, events `.started`,
  `.finished` (ran, without cuts); the root analysis is optimal beside an infeasible answer,
  and the warning explains it.
- 3d (`.limit` keeps what it found): safe. 40 of 2,000 fuzz models ended so, no point cut.

## Checked and found sound

- **No feasible point cut (ran).** 2,000 seeded models, half mixed, each with a planted point
  that `IncumbentRule` admits, built at the edge: sides at 0.9 of the rule's allowance,
  equalities, continuous coordinates 0.9e-7 outside their bounds, rows scaled 1e-3 to 1e6.
  10,905 bound sides tightened, 0 points outside a written bound, 0 models called infeasible.
  500 of them are kept as a test, which also pins whole integer bounds and
  "version = number of tightened columns".
- **Continuous bounds are written outward (ran)** by the row's allowance over the entry's own
  coefficient: usually about 1e-7, but 0.1 for y in 1e6·x + y ≤ 1e6 (x may lie 1e-7 below its
  bound). Loose, never tight.
- **On against off (ran), pure integer models.** Six settings (default rules or none; plain,
  `cuts: .default`, `presolve: .reduce`), 80 planted at the 0.9 edge and 80 infeasible by 1e-6
  to 0.5 each. The infeasible ones: `.infeasible` with the option in all 480 runs (without it 2
  end `.numericalFailure`, with cuts and no presolve). The planted ones: the same status and
  objective except seed 76 without a presolve (below, for step 6) and one `.numericalFailure`
  that becomes `.infeasible` by the root propagation (cuts, no presolve). I did not look at
  that model further; its point is one the fuzz above shows is kept without cuts.
  With sides within 1e-9 of the point or exact, 250 models each: no difference at all.
- **Unbounded root (ran):** the search behind it inherits the option; the same status, point and
  warnings with an integer part with and without a point.
- **Work limit (read and ran):** counted in work, never in time; propagation runs before any
  worker starts, so it cannot depend on threads. `.limit` leaves the row that passed the limit
  finished and its bounds written.
- **Option off (read):** the step's diff adds one branch behind `self.search.nodePropagation`, two
  static functions and a constant. Nothing else is read or written with the option off.
- The root LP, the cut loop and the root's expansion use the model's bounds, not the
  tightened ones (read); incumbents are admitted on `searchLP`, never on the global bounds.
- The constant stands once (`BranchAndBoundConstants.nodePropagationWorkFactor`), as D14 asks.

## Mutants (ran, all three in one build, each touching a different test)

All 27 tests of `NodePropagationTests` stayed green (`mutants.log`); each is killed by one of mine:
- work factor 10 → 11: `theWorkLimitIsTenPasses` (it also tells 9 apart);
- the engine's tolerances → `.default` in the call: `theRootPropagationUsesTheEnginesTolerances`
  (under a tolerance of 1e-3 it turns an optimal answer into `.infeasible`);
- `searchLP` → `lp` in the call: `theRootPropagationSeesTheCutRows` (rests on one seed of 600 and
  on what the separators find there; it may need a new seed if the cuts change).
`Constants.swift` and `BranchAndBound.swift` were put back; `cmp` with `scratch/` says the four
source files are the same.

## For other steps (no test)

- For step 6: without a presolve, 3 of 250 pure integer models whose planted point misses a
  side by 9e-8 (seeds 76, 124, 188 of `planted(edge: 0.9)`) are `.optimal` with the option off
  and `.infeasible` with it on; 2 of 250 at 5e-8 (76, 124), none at 1e-8 or below. The root
  propagation keeps the point in all three. My reading, not shown: a node LP with every integer
  fixed by the inherited bounds is called infeasible by the simplex, which is stricter there
  than the incumbent rule. The other direction occurs too (1 of 250 at 9e-8 and at 5e-8), and
  these models have no exact solution at that point.
- For step 6: F1 in this family, without a presolve: 7 to 9 of 250 mixed models `.optimal` with
  the option off end `.numericalFailure` with it on, at every edge from 0 to 0.9.
- For step 5 (read): the root's result reaches a worker only as bounds; each worker's own
  propagator starts with every row queued and does the base level again.

## Not checked

- The search on kit TRE-01.3 itself: everything ran on the tree after step 6.
- No run compares the option off with the code before the group bit for bit; that rests on
  the diff.
- Release build of the search; MIPLIB; several workers without `deterministic`; a cancellation
  (as opposed to the time limit) during the root propagation; the interior-point engine;
  maximisation by a test of its own; the cost of one actor call per tightened column.
