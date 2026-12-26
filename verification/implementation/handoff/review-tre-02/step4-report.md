# Review of step TRE-02.4: `DualProofPool` and its place in `SearchTree`

Reviewer: claude-opus-5-6. Tree: `step4/tree` (step 4's state). Test file:
`Tests/ZTronLPBranchAndBoundTests/ReviewTRE02Step4Tests.swift` (3 finding tests, all red;
9 confirmation tests, all green; 6.3 s in debug; `review.log`). The group's 14 tests are green,
the 84-search fingerprint with the option off among them (`group.log`).

No critical and no high finding. One medium, two low.

## Findings

### F1, medium (a false sentence; its effect was not met in a search). RAN
`Constants.swift:89-90`, comment of `dualProofDuplicateTolerance`; `DualProofPool.swift:255`, `equal`.
Test: `oneRayAtDifferentScalesIsHeldOnce`.

The comment says the tolerance protects the pool from one slot for every node that finds the
same combination of rows "with multipliers that differ in their last digits or by a factor".
Holds for raw rows, not for the cleaned rows the pool is meant to be given. `cleaned` lowers the
constant by 1e-9·(1 + |constant|); the 1 does not scale with the row, so after the division by
the largest coefficient L two copies of one ray are 1e-9·|1/L1 − 1/L2| apart. They count as
equal only while that is at most 1e-9: L = 1 against L = 1/3 is already two rows.
- Numbers: the ray (1, 1, 1)·s of `DualProofTests.cycle`, s = 1, 0.1, 0.01, 0.001: four rows
  held in place of one; x ≤ 0.50000000067, 0.50000000217, 0.5000000172, 0.500000167.
- Reach: with the later steps' kit (TRE-02.8) laid over my tree for one run, the whole searches
of up to 510 small models (a model whose root is not optimal is skipped, not counted)
  with `dualProofs` alone left 775 pooled rows and NO copy of this kind (`probe.log`). The
  largest coefficients there were 0.32 or more, so the margin is thin but it was not crossed.
- Cost only: slots, and passes over copies. No validity is touched.
- Smallest repair (not built): in `equal`, compare the constants with
  `tolerance * max(1, |ca|, |cb|, 1/sa, 1/sb)`. Or: divide the row by its largest coefficient
  before the relaxation in `cleaned` (step 3's file; changes the stored rows).

### F2, low. RAN
`DualProofPool.swift:252`, `equal`, the coefficient comparison. Test:
`aRowThatClosesABoxIsNotRefusedForOneThatDoesNot`.

A coefficient is measured against the row's largest, and a cleaned row may span 1e8: a small
coefficient may differ by about a tenth of itself and count as equal. Stored x + 1.10e-8·z ≥ 1.05, offered
x + 1.02e-8·z ≥ 1.05: refused, though it closes the box x = 0, z ≤ 1e8 (activity at most 1.02)
and the stored row does not (1.10). A closure is lost, never a point. This is the author's open
choice 4a and the doc of `equal` states the rule; the test puts a number on it. Constructed
rows, not met in a search.
- Smallest repair: compare each coefficient relative to itself (one line). F1 is unaffected.

### F3, low. RAN
`DualProofPool.swift:254-255`, `equal`. Test: `aRowIsEqualToItselfWhateverItsNumbers`.

`equal(row, row)` is false when constant / largest coefficient overflows (coefficients 1e-300,
constant 1e10): ∞ − ∞ is NaN. `add` accepts such a row (its numbers are finite) and would take
it at every offer. I know of no search that makes one.
- Smallest repair: `if a.coefficients == b.coefficients && a.constant == b.constant { return true }`
  first, or refuse in `add` a row whose scaled constant is not finite.

## What holds (each a green test, RAN)

- **`equal` as a relation**: reflexive (F3 apart), symmetric, blind to positive factors 1e-6 to
  1e6 on 500 drawn raw rows; the mirrored row is always another. The tolerance is 1e-9 on both
  sides of the edge (0.8e-9 in, 1.3e-9 out), absolute for constants below 1 and relative above.
- **Not transitive, harmless**: of 40 rows 0.7e-9 apart every second is held; a refusal does not
  move the stored row, so nothing drifts and stored rows are pairwise unequal.
- **Same left side, stronger constant**: both rows stay, in either order. The stronger one is not
  lost (except within the 1e-9 tolerance, where the first one in stays); the weaker one costs a
  slot for as long as it is not the idlest. Not promised otherwise; none seen in the 775 rows.
- One further tiny term (1e-11 of the largest): another row, both held. `usesCutoff` different:
  another row.
- **Capacity**: 1,500 rows into 1,000 slots: exactly the last 1,000 are held, bit for bit as
  offered but for `lastActive`; version 1,500. Ties: the lowest slot leaves (group's test). A row
  never active counts from the node that found it.
- **Snapshots**: an eviction raises the version, so `proofs(ifNewerThan:)` hands it out. An older
  copy is unchanged and keeps the evicted row, which is valid still (the pool never judges
  validity; Lean `R8_any_subset` covers removed and refused rows; I read it).
- **Actor**: `proofPool` is `private(set)` on the actor, the pool a `Sendable` struct of values:
  nothing is reachable without the actor (read). 8 tasks, 1,600 offers, 900 distinct rows: 900
  taken, version 900, 900 held.
- **Option off**: nothing in the tree's sources calls `addProof` or `proofs` in this step (read);
  a search leaves the pool at version 0; the fingerprint is green.
- `idleLimit` unread: said in the doc of `DualProofPool.idleLimit` and in the constant's comment.
- `ids` and `markActive` do NOT exist in this step (step 7 adds them), so no test in the file
  names them. Run once on the overlay instead (`ProbeOverlay.swift`, green): ids unique, never
  reused over 50 adds at capacity 3; a mark on an id that has left, on -1 or on 9999 changes no row.
- `BranchAndBoundAnalysis`: no counter and no promise of one in this step.

## Cost (RAN)

| | debug, in the package | `-O`, the struct alone with stubs |
|---|---|---|
| `add` at capacity, 50 terms, rows on columns of their own | 5,000 in 3.8 to 9.9 s, 0.8 to 2.0 ms each | 4 µs |
| `add`, 1,000 stored rows on the same columns, differing in the constant alone | 48 to 51 µs a pair, so about 50 ms an `add` (extrapolated from 20 adds against 200 rows: 0.19 to 0.21 s) | 116 µs |
| the same with 2,000 terms | not run | 6.2 ms |
| `proofs(ifNewerThan:)`, 1,000 rows | 1.3 to 2.3 µs: a reference, no deep copy | not run |
| `add` while a worker holds a copy (the array of rows is copied, not their numbers) | not run | 21 µs |

Bounded by capacity × support, so not a finding. The worst case is spent inside the actor.
`equal` recomputes both rows' largest coefficient for every pair before it looks at a first
coefficient; a stored scale would remove most of it.

## Mutants (one build, chosen by an environment variable; `mutants.log`)

| Mutant | Group's three pool tests | My tests |
|---|---|---|
| 1 negative factor counts as equal | red (`thePoolHoldsEachRowOnce`) | red |
| 2 newest row evicted | red (`aFullPoolDropsItsOldestIdleRow`) | red |
| 3 version never raised | red (all three) | red |
| 4 version not raised on an eviction | red (`aFullPool…`) | red |
| 5 tolerance 1e-7 | **green** | red (`theToleranceIsOneInABillion`, the chain) |
| 6 tolerance 1e-11 | **green** | red (same two) |
| 7 ties: the last slot leaves | red (`aFullPool…`) | green |
| 8 largest coefficient without the absolute value | **green** | red (`equalIsReflexive…`) |
| 9 constant compared absolutely, not relatively | **green** | red (`theToleranceIs…`) |

The three the brief names are all caught. The row's number, 1e-9, is held by none of the group's
tests (they try 1e-12 and 1e-6); the confirmation suite closes that.

## Remarks, no finding

- Open choice 4b (a refusal does not touch `lastActive`): the report's reason, "a row found again
  is a row that did not close the node it was found at", is not general. A worker whose copy is
  older than the row never tried it. The rediscovery is then a sign of use the pool ignores, and
  the row may leave as idlest. Cost only; a choice, documented in the code.
- The author's known finding on the tolerance of a pooled row (Σ|y_i|): a `DualProofRow` keeps no
  trace of the multipliers, so no reader of the pool can widen by them later; that repair has to be
  made in `fromRay`, or the row needs a field. Whether a search can LOSE its optimum by it I
  did not measure: nothing in this step reads the pool.

## State of the tree

`Constants.swift`, `NodeLPStrategy.swift`, `SearchTree.swift`, `DualProofPool.swift` are the same
as `scratch/` (`cmp`). `Sources` and `Tests` equal base + kits 1 to 4 (`diff -rq`) but for my
test file. The final `review.log` and `group.log` were made after the restore.

## Not checked

Ageing (TRE-03.5) and deterministic order of `addProof`; rows with `usesCutoff` in use; duplicates
in long searches (MIPLIB) or at a full pool in a real search; the package in release; several
workers in a real search with the option on; whole test targets.
