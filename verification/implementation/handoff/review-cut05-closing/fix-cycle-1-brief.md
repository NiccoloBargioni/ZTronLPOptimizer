# Fix cycle 1 of the high finding of the closing review of CUT-05 (Gomory cuts: the row's own column)

You repair one defect in a Swift package, tests first. Work **only** in the scratch copy
`/private/tmp/claude-501/s/496794050816/scratchpad/pkgfix` (a full copy of the package; build and
test there with `swift test --filter …`). Do not write anywhere else except your delivery folder
(below). `/Users/admin/Documents/ZTronLPOptimizer` is read-only for you (the specification and the
Lean files are there). Do not commit, do not download anything, do not start other agents.

## What the code is
`Sources/ZTronLPBranchAndBound/Cuts/` builds Gomory mixed-integer cuts with a proof of validity
(specification: `/Users/admin/Documents/ZTronLPOptimizer/SPECIFICATION-v0.2.md` §6.5; rows
CUT-05.7 to CUT-05.16 near line 4170).
- `Tableau.row(ofBasicColumn: j)` (`Tableau.swift`): the row of a multiplier ρ (one `btran`, the
  components of basic logicals other than j set to 0), ρᵀ·[A −I]: an entry `(entry, low, error)`
  by `measuredDot` on every structural column (the exact coefficient is within `error` of
  `entry + low`), and `(−ρ_i, 0, 0)` on the logical of every row with ρ_i ≠ 0. **Any ρ gives a
  valid row** (`W1_row_identity`, `verification/lean/GomoryWholeRow.lean`). `Row.basicColumn` is j.
- `GomoryCuts.gomoryRow` (`GomoryCuts.swift`, the last function) = `shifted` (which calls
  `eliminate` for columns without a bound) → `coefficients(of:)` → `settleSmallTerms` → the cut
  Σ γ_j·t_j ≥ 1 − relaxation. Read the docs of these functions and of `Tableau.Row` first.

## The defect (high; two red tests exist)
In the exact tableau the row of column j has 1 on column j. The computed ρ gives "1 with the
rounding of the solve": for the one-row problem `3·x0 + x1 = 7.5`, ρ = fl(1/3) and the own entry is
`(1.0, low −2⁻⁵⁴, 0)`, exactly 1 − 2⁻⁵⁴.
- An integer column **without a bound** takes no part in the shift only when its entry is exactly
  an integer (`takesNoPart` in `shifted`). So the row's own column is sent to `eliminate`, and the
  row is eliminated against itself: the fraction is lost (`.fraction`), or the cut speaks of other
  columns and is not violated, or the row is refused `.unbounded`. On 12,000 generated problems
  (correct factorization): of 643 rows of a free integer basic column, 228 give a cut violated by
  0.99 or more, 225 a cut that is not violated at all, 168 are refused. With a bound on the
  column the same rows give their cut (2,907 of 2,940).
- With a bound, the rounding of the own entry is a term on the own column, and it costs its γ times
  the column's distance from its bound: about 2⁻⁵⁴/min(f₀, 1 − f₀) × distance, half the violation at
  a distance of 1e15.

Red tests, both in `Tests/ZTronLPBranchAndBoundTests/CutReviewFindingTests.swift` (a suite of tests
that fail on purpose, one per open finding; 40 tests, 56 issues today):
- `theRowOfAnIntegerColumnWithoutABoundGivesItsCut` (2 issues today: both rows `.fraction`)
- `theRoundingOfARowsOwnEntryCostsNothingHoweverFarItsBound` (1 issue today)

## The repair, decided; build exactly this
**The cut is built from the multiple of the row that has exactly 1 on its own column.** The row of
ρ/α_j (α_j the exact own entry) is the row of another multiplier, so it is as valid as the row of ρ,
and its own entry is exactly 1. Its other entries are α_k/α_j, known within a bound that the code
measures. Proved in `/Users/admin/Documents/ZTronLPOptimizer/verification/lean/GomoryOwnColumn.lean`
(read it; cite its theorem names in the docs you write, and only names that exist in it):
`N1_scaled_entries`, `N1_scaled_logical`, `N1_scaled_row_identity` (the scaled row is the row of
ρ/α_j: an identity), `N2_own_entry_is_one`, `N2_zero_stays_zero` (a multiplier at 0 and a column
without an entry stay so), `N3_entry_bound`, `N3_measured`, `N3_weaker_bound_is_valid`,
`N3_own_entry_nonzero`, `N3_unit_is_noop`, `N3_note_denominator_must_be_L` (the bound is divided by
the certified `L`, never by `|A|`), `N4_own_column_exempt` (everything in one statement, for a row
as `row(ofBasicColumn:)` gives it: the own column is stored as exactly `(1, 0, 0)`, which the
exact scaling makes true, and every other column and every logical carries the bound of N3; its
conclusion is what the functions after it assume of a row), `N4_measured`, `N5_*` (the one-row
model above: the cut `(2/3)·x1 ≥ 1` holds at every integer point and is tight; no double ρ has an
integer own entry there).
What its author asks you to keep in mind: (1) the own column is the only one that becomes exact;
any other integer column without a bound still takes part unless its entry is exactly an integer;
(2) every error grows by 1/L, so a column whose stored value is 0 with an error `e_k > 0` keeps
`e_k / L`; (3) the logicals are scaled like the structural columns (pairing the old `−ρ_i` with
scaled structural entries is the row of no multiplier); (4) the right-hand side must come from the
scaled entries, which it does when the scaling happens before `shifted`.

One new function in `GomoryCuts.swift`, pure, on a row (suggested name `scaledToOwnColumn(_ row:
Tableau.Row) -> Tableau.Row`; keep to the file's naming if you find a better one), and one call:
`gomoryRow` passes its row through it before `shifted`. `shifted`, `eliminate`, `coefficients`,
`settleSmallTerms`, `Tableau.row(ofBasicColumn:)` and `Cut.clean` do not change in code.

What the function returns, with `(v, l, e)` the own entry (in `structural` when
`basicColumn < n`... the row does not carry n: find the own entry as the functions around it do, or
take what you need as a parameter and say so) and `A = v + l`:
1. **Unchanged**, bit for bit, when the row has no entry on its own column; when a number of the
   own entry is not finite; when the own entry is exactly `(1, 0, 0)`; and when the own entry
   cannot be told from 0: `L = |v| − |l| − e`, every operation rounded **downward**, is not above 0
   (`N3_own_entry_nonzero` needs `0 < L ≤ |A| − e`).
2. Otherwise the own entry becomes `(1, 0, 0)` and every other entry `(v_k, l_k, e_k)`, structural
   or logical, becomes `(C.value, C.low, E)`:
   - `C`, the stored quotient, is a pair computed to second order: a first quotient
     `c1 = fl(v_k / v)`, the residual `v_k + l_k − c1·v − c1·l` measured with the file's own
     error-free helpers (`Tableau.addProduct`, `Tableau.renormalized`), a correction
     `c2 = fl(residual / v)`, and `C` the pair of `c1` and `c2` as `renormalized` gives it. Any `C`
     is valid (`N3_entry_bound` holds for every `C`); this one makes the bound small.
   - `E` is the bound of `N3_measured`, every operation rounded **upward** (and the division by
     the `L` above): `(e_k + |R̂| + r + |C|·e) / L`, where `R̂` and `r` are the value and the error
     of the residual `v_k + l_k − C·(v + l)` **measured again for the stored `C`** with
     `addProduct` (all four products of the two pairs), `|R̂|` taken as `|value| + |low|` of the
     renormalized result, and `|C|` as `|C.value| + |C.low|`.
   - An entry whose three numbers come out 0 is left out, as everywhere in these files.
   - If any number of any result is not finite, the function returns the row **unchanged** (the
     row as it came is as valid as it was; a healthy row must not be refused for the scaling).
3. `basicColumn` and `value` are what they were. The order of the entries is kept.

Why the rest follows without new mathematics: the result is "a row of a multiplier with every entry
known within its error", which is all `shifted`, `eliminate`, `coefficients` and `settleSmallTerms`
assume (`N4_scaled_row_with_bounds`). An own column that is a free integer column then takes no
part (`takesNoPart`: entry 1, low 0, error 0), and one with a bound is an integer term with the
coefficient 1 and no error. `eliminate` never takes a row that holds another column without a
bound, so a free own column keeps its 1 through every elimination (pin this with a test).

Docs to bring in line (plain sentences, what is guaranteed and assumed, the Lean names; no history
beyond one clause): the new function; `gomoryRow` (its steps and "Assumes"); the paragraph of
`shifted` and of `Shifted.Term`/`takesNoPart` that says which columns take no part, where it helps
to say that `gomoryRow` hands in a row with 1 on its own column; `Tableau.Row.basicColumn` or
`row(ofBasicColumn:)`, one clause that the own entry is 1 only to the rounding of the solve.

## Order of work (tests first; the owner's rule)
1. Read the functions and their tests (`Tests/ZTronLPBranchAndBoundTests/CutTests.swift`, about
   6,700 lines: search by function name, do not read it whole; `CutTests+ReviewGaps.swift` is an
   extension of the same suite with the tests that closed review gaps).
2. Run the two red tests and save the log (they must fail as stated above).
3. Write the tests of the new function **before** it, in `CutTests.swift` (suite `CutTests`), and
   show them red against a stub that returns the row unchanged (save the stub as a diff and the red
   log). At least:
   - unchanged, bit for bit (compare every number of every entry): own entry `(1, 0, 0)`; no own
     entry; own entry `(0, 0, 0)`-like or not certain (for instance `(2⁻⁶⁰, 0, 2⁻⁵⁹)`); a number
     of the own entry not finite; a result that would overflow;
   - the one-row model by hand: own `(1, −2⁻⁵⁴, 0)`, x1 `(fl(1/3), 0, 0)`, the logical
     `(−fl(1/3), 0, 0)` → own `(1, 0, 0)`, and for the two others the exact doubles of `C.value`
     and `C.low` and the exact `E`, each **derived in the comment** (the exact quotient is 1/3:
     show that `|1/3 − (C.value + C.low)| ≤ E`, with the numbers);
   - exact scalings: own `(−1, 0, 0)` negates every entry and keeps every error; own `(2, 0, 0)`
     and `(0.5, 0, 0)` halve and double exactly, errors too;
   - an own entry with an error: what it adds to every `E` (`|C|·e / L`), by hand on one entry;
   - an entry `(0, 0, e_k)`; a row whose own column is a logical (the row of a basic logical);
   - on the rows of real problems (the 30 solved LPs of the suite and the netlib problems; see
     `solvedNetlibProblems()` and the helpers the measurement tests use): the result has `(1, 0, 0)`
     on its own column whenever the function's condition 1 does not apply, the same columns and
     rows as before in the same order, and every `C.value` within 1e-9 relative of
     `entry_k / entry_own` in plain doubles; say how many rows were not exactly `(1, 0, 0)` before;
   - at the level of the cut: the models of the two red tests (free, with the second row, and with
     the bound of −4e15): the cut holds at **every feasible integer point** of each model (x0 from
     its row; evaluate as the tests of CUT-05.16 do, with `isAPoint(of:_:)` and
     `spare(of:lp:at:)`) and is violated at the LP point by 0.99 or more;
   - a free nonbasic column that shares its only row with the free own column is `.unbounded`
     with that column, and the own column is never the one named or eliminated.
4. Build the function and the call. Then every test whose numbers the scaling moves is
   **re-derived for the scaled row, not weakened**: list each with its old and new expectation and
   the reason. I expect movement in the tests that go through `gomoryRow` on rows whose own entry
   is not exactly 1 (`theRowOfASolveThatIsOffStillGivesAValidCut` and the other tests of
   CUT-05.16, the textbook and netlib measurements) and none in the tests of `shifted`,
   `eliminate`, `coefficients`, `settleSmallTerms` and `Tableau` on their own.
5. The measurement tests (`theCostOfRaisingSmallTermsIsMeasured`,
   `theCostOfRaisingSmallTermsOnTheNetlibProblemsIsMeasured`, helper `smallTerms(of:)`) follow the
   chain by hand: give them the new step where `gomoryRow` has it, re-record the numbers that
   move, and report a table old → new for every recorded number that changed (cuts, refusals by
   reason, lost, weakened, kept terms, the preview of §6.7: 322 / 562 / 46 / 216, the loss sums).
   A number that gets **worse** (fewer cuts, more lost) is reported first and separately.
6. In `CutReviewFindingTests.swift`: the two red tests must pass **unchanged** (do not edit them;
   if one cannot reach its claim, say what the numbers are and why, and stop there). When they
   pass, move them, unchanged but for the tense of the doc comment, to the end of
   `CutTests+ReviewGaps.swift` (with the two private helpers they use, `violation(of:lp:at:)` and
   `cutOfTheRow(of:lp:basis:at:)`, copied: the other tests of the findings suite still need
   theirs). Every other test of that suite stays as it is and must still fail; say for each one
   whose issues or messages change what changed (I expect the middle sentence of
   `theDocsOfTheShiftOnADistanceOnAnIntegerEntryAndOnARefusal` to be touched by your doc edits:
   report, do not edit the test).

## Hard rules
- Validity first: no change may let a cut's right-hand side rise or a coefficient fall below what
  the proofs cover. If the repair as specified can give an invalid cut, or refuses a row that is
  accepted today for a reason other than its fraction moving across 0.01 or 0.99, **stop and
  report** with a failing test; do not design a different repair.
- No new refusals, no thresholds, no `.nextUp`/`.nextDown` beyond what the helpers do, no literal
  constants (the package lints them: `Scripts/lint.sh` from the package root; in this scratch copy
  it shows three known lines about `Cuts/Cuts.swift` and two about
  `Tests/ZTronLPSimplexTests/UnscaledResolveTests.swift`, and nothing else may appear).
- If a finding turns up on the way (anything wrong you did not expect), write a failing test for it
  in `CutReviewFindingTests.swift` and report it; do not fix it unless it blocks you.
- Keep to the files' style. Doc comments say what a function guarantees and assumes.

## Done means
- `swift build --build-tests` clean of warnings in the files you touched.
- `swift test --filter 'ZTronLPBranchAndBoundTests.CutTests'`: green (125 tests today, plus yours).
- `swift test --filter 'ZTronLPBranchAndBoundTests.CutReviewFindingTests'`: the 38 tests you did
  not move fail as before (name every difference).
- Deliver to `/private/tmp/claude-501/s/496794050816/scratchpad/kits/CUT-05-closing-fix1/`:
  `files/` (a copy, same relative paths, of every file you changed), `red-findings.log` (step 2),
  `red-stub.diff` and `red-new-tests.log` (step 3), `green.log` and `findings.log` (the two filters
  after the change), `lint.log`, one `.diff` per changed file against
  `/Users/admin/Documents/ZTronLPOptimizer` (`diff -u`).
- Final message (plain text, it is all I see): what you changed per file with line counts; the new
  tests with every hand value and its derivation in one line each; each re-derived test with
  old → new; the table of point 5; the netlib counts of rows whose own entry was not exactly 1;
  anything you found; anything not done. Do not write a report file.
