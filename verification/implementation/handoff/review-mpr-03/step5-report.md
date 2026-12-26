# Review of step MPR-03.5 (the substitution, the step `.doubleton`, the 1e8 limit)

Reviewer: claude-opus-5-6. Tree: `step5/tree` (steps 1 to 5). Test file:
`Tests/ZTronLPCoreTests/ReviewMPR03Step5Tests.swift`, 16 tests, 7 red (one per finding), 9 green, 1.3 s in
debug (`step5/review.log`). "Ran" and "read" say how each thing is known. The names the tests use are
unchanged in kit MPR-03.7 (by diff; the file was not compiled there). `substitute(doubleton:)` is the same
code in that kit, so the findings stand after step 7.

**In one paragraph.** The arithmetic of §7.8 is right: signs, fill, cancellation, infinite sides, cost and
constant, counts, activity. Everything is decided before the first write. What is missing is a look at the
*size* of p and q. Two of the findings are wrong reductions by the brief's scale. Both need unusual data, and
neither appeared on 200 models of whole numbers or 200 in decimals.

## Findings

### 1. Critical. A crossing within the tolerance leaves x_j outside its bounds by |q| times half the gap
`PresolveRules+Doubleton.swift:478`, `substitute(doubleton:work:)`, the call of `moveBounds(_:to:)`.
Test `aCrossingWithinTheToleranceDoesNotThrowTheRemovedColumnOutOfItsBox`.

`x0 + q·x1 = q`, `x1 ≥ 1 + 8e-8`, x0 in [0, 1], x1 in [0, 1.0005], and three rows with x2. The point
(0, 1, 0.3) misses the model by 8e-8, inside the tolerance. The end x1 ≤ 1 that x0 supplies crosses
1 + 8e-8. `normalizeBounds` takes the middle, 1 + 4e-8, and the substitution is made. x0 then comes back as
**−0.04 for q = 1e6 and −4 for q = 1e8**, where the model says x0 ≥ 0.

- Ran: the rules of one pass under `Rules.milp`, called in the order of `runPasses`, then x0 from the
  recorded row (the formula of step 6). Not run: `Presolve.run` and a search.
- How likely: the bounds must cross by 0 to 1e-7 and q must be large. On most variants I tried, M1 or the
  other choice of the leaving column ended the run as infeasible first; the finding needs M1 to be silent
  (here the 1e-3 improvement threshold) and x_j to be the shorter column.
- Rule P6 had the same defect ("nothing limits the ratio", its critical finding of 2026-12-13) and got
  `impliedFreePromisesHold()`. The doubleton has no such check. By reading: `singletonRows()` in a later pass
  can also move x_k up to 1e-7 outside its box, with the same effect; no test for that path.
- Smallest repair: before the first write, where the new ends cross, refuse unless `|q|·gap` is within the
  feasibility tolerance. For the later pass, ask P6's promise check about doubletons too. The collapse
  itself is step 4's `moveBounds`; the substitution is what drops x_j's bounds.

### 2. Critical by the brief's scale, rare data. The shift `a_rj·p` can wipe out a row's own digits
Line 405, applied at 487: `let shift = entry.value * p` is tested for being finite and nothing else.
Test `theShiftOfARowBoundDoesNotLoseTheRowsOwnDigits`.

`x0 + x1 = b`, `x0 + x2 ≤ 10.3`, x0 in [0, 20]. Every number of the second row is at most 20. Its new bound
is `fl(10.3 − b)`, which is off by **7.6e-7 for b = 1e10 and 4.9e-5 for b = 1e12** (tolerance 1e-7). The
bound moves inward or outward with the data, so points are lost or gained. The point (10, b − 10, 0.3) holds
the model in doubles.

- Ran. The error passes 1e-7 from about |a_rj·b/a_j| = 2e9 on.
- The workspace has the number: `ruRounding` holds the loss, but an engine never sees it. The constant
  `c0 + c_j·p` has the same weakness (read).
- Smallest repair: refuse where the rounding this shift adds to a finite side is above the feasibility
  tolerance and above the rounding floor of the bound the side had. Exact data adds 0 and is never refused.

### 3. High (a healthy case refused). The 1e8 limit refuses substitutions that leave the row no worse
Line 441, the guard `abs(value) <= limit·smallest, largest <= limit·abs(value)`.
Test `theLimitDoesNotRefuseARowTheSubstitutionLeavesNoWorse`.

- (a) A row that spans more than 1e8 as given refuses every written coefficient, also for q = ±1, which
  writes the same magnitude back. With one big M of 1e9 in the row: **100 of 100** models refused.
- (b) The entry of x_j counts although it leaves: `x0 + 1e9·x2` with x0 = p − 1e9·x1 would become
  `−1e9·x1 + 1e9·x2`, a better row, and is refused.
- Ran. Effect: a reduction not made, no wrong answer. It is the literal reading of §7.8; the owner's rule
  asks for the weaker test.
- Smallest repair: compare spreads. Refuse only where largest/smallest of the row *after* the substitution
  is above both 1e8 and the spread before.

### 4. Medium (cost). The work limit does not count what the row view walks
Line 416, `work += stored.count`; the walk is in `PresolveWorkspace.entries(ofRow:)`.
Test `theWorkLimitCountsTheWalksOfTheOverlay`.

For an edited row, `entries(ofRow:)` walks each overlaid column down to the row. With 200 equations
`t_i + x_i = 4`, one long row Σ t_i and 100 further rows per x_i, the limit is 422,000 entries. Counted and
walked entries together reach it after **89 rows** (30,883 counted, 399,432 walked); the pass takes all 200.

- Ran (a count, no clock). The walks grow with rows² × column length, the counted work with rows².
  Extrapolated, not run: 13,000 equations with columns of 1,000 would walk about 8e10 entries in one pass.
- Smallest repair: add the length of each overlaid column met to `work`.

### 5. Medium. The 1e8 limit does not bound q, and a comment says it does
`PresolveRules+Doubleton.swift:219`, header of MPR-03.4: "far inside the feasibility tolerance for any ratio the
rule's 1e8 limit lets through". Test `anEndOfTheKeptColumnKeepsTheRemovedColumnInItsBoxForEveryRatioTaken`.

The limit looks at coefficients written into other rows. A column without another row leaves with any q; the
cost and the bounds are not looked at either. `x0 + 1e13·x1 = 1e12`, x0 in [0, 1]: at the upper end
fl(0.1), x0 = **−5.6e-5**.

- Ran. Graded medium because without the rule the same 5.6e-5 would be a miss of the equation, beside terms
  of 1e12; the rule turns it into a miss of a bound of size 1.
- Smallest repair: refuse where the rounding of a transferred end times |q| is above the feasibility
  tolerance; or correct the sentence.

### 6. Medium. Four sentences the step makes false (still there in kit MPR-03.7)
Test `noSentenceSaysTheRuleIsNotThere`.

- `Presolve.swift:63`, header: doubleton equations have "no rule behind them yet".
- `Presolve.swift:224`, the member `.doubletonEquations`: "(reserved)".
- `Presolve.swift:416`, `Statistics.boundsTightened`: the list of who counts there lacks the doubletons.
- `PresolveRules+FreeColumnSingletons.swift:237`, header: "Doubleton equations are mode `.reduceMILP` and not
  built".

Also, no test: the comment on `doubletonCancellationUnits` allows "up to two more" units for decimal data.
Four coefficients are rounded, so it is up to four more. The value 4 is fine in practice (below).

### 7. Low. A dropped entry leaves no trace in the row's rounding number
Line 436, `new = nil`. Test `aDroppedEntryIsInTheRowsRounding`.

`x0 + x1 = 0`, `x0 + (1 + 2⁻⁵¹)·x1 ≥ 3e-7`, x1 in [0, 1e9] holds exactly at (−1e9, 1e9). The entry is
dropped and `emptyRows()` answers **infeasible**.

- Ran. The error of a drop is at most 4.4e-16·|a_rj·q|·max|x_k|, so the 1e-7 tolerance covers it only up to
  |a_rj·q|·max|x_k| of about 2.2e8. A wrong "infeasible" is critical by the brief's scale; I grade it low
  because the decision lies within 4 rounding units of the row's own terms.
- Smallest repair: add |dropped value| × max|x_k| to the row's two rounding numbers where that is finite.

## The brief's questions

- **The row as worded:** met. The author's readings (which entries the limit compares, 4 units for a
  cancellation, the order of a pass, the work limit) are safe except as findings 3 and 4 say.
- **An entry kept at 1e-19 beside 1:** cannot happen. The limit refuses it, because x_j's own entry and
  x_k's old one are in the comparison (read).
- **Is 4 units enough?** Python with exact fractions, 800,000 random decimal cancellations: largest leftover
  3.74 units, none above 4. For the second substitution of a chain that cancels in intent, 1.3 to 1.5 % of
  400,000 leave more than 4 units (up to 10,000). Such an entry is refused by the limit: a reduction missed,
  nothing wrong.
- **How often the limit refuses:** 0 of 300 on the author's step 5 models (his log), 0 of 400 substitutions
  on my 200 decimal models. I did not count it on the 100 models of step 6.
- **Is a refusal total?** Yes (read, and the author's test). Step 4's transfer is computed before and written
  after the decision.
- **Earlier steps that read their row in the postsolve:** only P5 and P6 sum over a row (read:
  `undoRowDefinedColumns`). Fixed, forced, dominated and empty columns carry values; the merge of P8 carries
  boxes; the dual side is not owed in this mode. In step 5 alone P5 and P6 still read the compiled row, as
  the author says; step 6 adds `rowsAsRecorded`. No test of mine: in this tree `expandPrimal` gives x_j no
  value.
- **The helper in `PresolveTests.swift`** (`attainingColumn`) zeroes the duals of rows that earlier steps
  removed. A doubleton's row would need that too, but no run that calls the helper names the rule. Harmless.
- **Edits outside the row's files:** each is what the author says. `valueRounding` defaults to 0 and is behind
  `if valueRounding != 0`, so other callers keep their bits (read).

## Checked and found sound (green tests)

- `everyCachedQuantityIsThatOfAFreshWorkspace`: 200 seeded models, infinite bounds among them. After one
  substitution the counts, the finite and infinite parts of the activity, the row bounds and both views equal
  those of a fresh workspace on the assembled problem.
- `theRecordHoldsWhatTheDualsNeed`: over a chain of two, the record gives duals with d_j = 0 and d_k = d'_k,
  exactly.
- `aSecondRowOfTheSamePairIsJudgedAsAnEmptyRow`: a parallel row in decimals holds; a contradiction ends the
  run.
- `aPointOfADecimalModelSurvivesAChain`: 200 models, 400 substitutions, worst difference 3.4e-13.
- The five tests that kill the mutants below.
- By reading: hashes are rebuilt per pass; M3 asks for exactly whole coefficients each time it runs; the
  clique table is built from the reduced problem.

## Mutants (ran, all five together in one build)

All 152 tests of `PresolveMILPTests` passed with the five in place. Each is killed by one new test. Because
they ran together, "each survives alone" is an inference.

| mutant | killed by |
|---|---|
| `constantRounding` stays 0 | `theRoundingOfTheQuotientIsAccountedInTheRow` |
| the loop over `storedZeros` dropped | `aStoredZeroOfTheRemovedColumnLeavesTheCount` |
| the limit also reads columns that have left | `anEntryOfAColumnThatHasLeftIsNotInTheLimit` |
| a row x_j stores twice planned from the old entry | `aRowTheRemovedColumnStoresTwiceIsRewrittenWhole` |
| 4096 units for a cancellation instead of 4 | `fourUnitsAreACancellationAndSixAreNot` |

The sources are back byte for byte (`cmp` and `diff -rq` against the originals).

## For other steps

- Step 4: the collapse in `moveBounds` (finding 1) and the sentence of finding 5 are in its code.
- MPR-04: the record has c_j and column j, not c_k and column k as they were. The row's formula for a
  transferred bound asks for those; the identity `d_k − q·d_j = d'_k` gives the same from the record and d'_k.

## Not checked

- `Presolve.run`, `expandPrimal` or a search with the rule in the pass (step 6), and any engine.
- The test file on kit MPR-03.7 (names compared only).
- The MIPLIB corpus: `tree/.corpora` is a link into the owner's checkout, which the brief puts out of bounds.
- The time of a pass (finding 4 is a count), a release build, and maximisation.
