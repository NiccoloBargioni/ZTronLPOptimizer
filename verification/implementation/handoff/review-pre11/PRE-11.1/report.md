# Review of step PRE-11.1 (Opus 5.5 at high effort, 2026-12-12)

The reviewer's final message, saved by the session as it came. Brief: `../brief.md`.

**PRE-11.1 review: 0 critical, 0 high, 1 medium, 1 low.**

The step can stand as it is. The predicate does what its row says and the row's test holds the row's claim. Two things need attention: the medium finding is better closed before PRE-11.2 divides by the entry, and three of the author's decisions have no test.

## Findings

**F1 (medium): an entry whose quotient overflows is accepted.**
- **Where:** `freeSingletonEntry(column:)` in `PresolveRules+FreeColumnSingletons.swift`.
- **What is wrong:** it refuses an entry that is not finite, but it accepts a finite entry that the rule cannot divide by.
- **Smallest example:** `1e-300·t + x = 1`, t free with cost 1e10, x in [0, 1]. Every datum is finite.
- **Measured:** the entry is accepted as (row 0, coefficient 1e-300). Then the dual of PRE-11.4 (c_j/a_ij), the cost transfer of PRE-11.2 (c_j·a_ik/a_ij with a_ik = 1e10) and the constant (c_j·b/a_ij) all come out as +inf.
- **How reachable:** through `Compile`, coefficients below 1e-14 are dropped (`dropTolerance`), so this needs constructed data, such as a directly built `CompiledLP` or huge costs. Hence medium.
- **What should hold:** a column the rule takes has finite quotients. The guard could live here or in PRE-11.2.
- **Test:** `findings/PRE111FindingTests.swift`, `aRecognisedSingletonHasFiniteQuotients`. It fails on the code as it stands.

**F2 (low, wording): one sentence of the header is false.**
- **Where:** the file header says a row that a slack widened "is an equation only where the slack had one value ... otherwise its bounds differ".
- **Smallest example:** `s + t = 1`, s in [0, 1e-20] with cost 0, t free. P5 widens the row to rl = fl(1 − 1e-20) = 1 and ru = 1.
- **Measured:** rl = ru = 1, rlRounding = 1e-20, and the predicate says t is a free singleton.
- **Consequence:** taking the row as an equation is sound in doubles, because the rounding is accounted. Only the sentence is wrong.
- **Test:** `aRowASlackWithARangeWidenedIsARange`, in the same file. It states the sentence and fails.
- **Follow-on (not checked):** for PRE-11.4 and 11.5, P5's postsolve picks the slack's bound from the side of the row that is active. With equal bounds and a nonzero dual from P6, both sides are active.

## Gaps in the tests

Each mutant below survives the rule's whole suite: 169 tests in `ZTronLPCoreTests.PresolveTests`. Each is killed only by its gap test in `mutants/PRE111GapTests.swift`. On the step's code, all 172 tests pass (169 plus the 3 gap tests).

| Mutant | Change | Killing test | Why the suite misses it |
|---|---|---|---|
| `mutants/M1-nan-skipped.diff` | a NaN entry is skipped like a zero | `aNaNBesideAGoodEntryIsCounted` (NaN in r0, 1 in r1) | the suite's NaN case has a single entry, where skipping the NaN also gives `nil` |
| `mutants/M2-rows-counted.diff` | rows are counted instead of entries | `twoEntriesInOneRowAreRefused` (entries 1 and 2 in one row) | the author's "refused" decision has no test |
| `mutants/M3-negzero-counted.diff` | a stored −0.0 counts as an entry | `aStoredNegativeZeroIsNoEntry` | the suite's stored zeros are all +0.0 |

## Confirmations

**By run:**
- The rule's suite is green (172 with my gap tests).
- `freeSingletonsAreRecognised` holds the row's claim: true for planted singletons (all 400 of the 100 instances, in their planted rows), false for an inequality row, a bounded column and an integer column.
- `FreeColumnSingletons.lean` compiles cleanly with core Lean 4: no errors, no `sorry`, only the standard axioms. The theorems the header cites exist: `expand_satisfies_row`, `row_defines_column`, `expanded_basis_needs_a_nonzero_entry`.

**Read, not run:**
- The working bounds `xl`, `xu`, `rl`, `ru` are the ones read. Column bounds change only through `setBounds`, and the one loosening (the midpoint collapse in `normalizeBounds`) stays finite. So "a free column was free in the problem as given" holds.
- A free continuous column cannot cross its bounds, so skipping `normalizeBounds` is sound.
- `substitute` takes the same product off both sides of a row, so an equation stays one, or both sides become the same infinity, which the predicate refuses. The claim that a one-ulp range row cannot come from the presolve's own arithmetic holds for `substitute`, except through P5 as shown in F2.
- A NaN in a row bound fails `==`, so it is refused. rl = 0.0 with ru = −0.0 counts as an equation, which is right.
- The predicate writes nothing, so the notes' items 1, 2 and 6 are not touched by this step.
- The doc comments match the code, apart from F2.

**The author's open decisions:**
- Exact `rl == ru` with no tolerance is the safe reading. Reading a near-equal range as an equation would fix the row at one value and cut off feasible points.
- Counting entries rather than rows matches P5.
- Treating a NaN or an infinite entry as an entry is sound.

## Not checked

- The later steps PRE-11.2 to 11.6: reduction, postsolve, basis, and the rule in `.all`.
- Interplay inside one pass when P5 and P6 both see a free column with cost 0.
- `.reduceMILP` and `.boundsOnly`: the predicate does not read the mode, and the pass will have to.
- A NaN or infinite cost c_j: the predicate does not read costs.
- The planted generator itself.
