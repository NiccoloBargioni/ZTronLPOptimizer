# Brief: group TRE-03 (dual proofs from the cutoff; the pool), steps 1 to 6

Read `/private/tmp/claude-501/s/149215044765/scratchpad/briefs/RULES-author.md` first: it is
part of this brief.

- GROUP = `TRE-03`. PKG = `/private/tmp/claude-501/s/149215044765/scratchpad/lanes/t2/pkg`
  (a lane copy at the repository's state of now: group TRE-02 with its repairs of today,
  the search repairs of today, group DEF-00; a debug build that needs one rebuild),
  S = `/private/tmp/claude-501/s/149215044765/scratchpad/tre03` (`base` is that state).
- Read, in this order:
  1. `R/SPECIFICATION-v0.2.md`: the rows under "##### TRE-03" (line 5324), design §8.9,
     and §13.17 item 79 (what TRE-02 left open and what was repaired today).
  2. **The proofs come first and overrule the rows where they say so:**
     `R/verification/lean/DualProofs.lean` and its report
     `R/verification/implementation/handoff/redgreen-tre-02/lean/REPORT.md`: section 1
     (what is false as worded: several of YOUR rows are named) and section 3 ("What the
     Swift author must do differently from the rows": every point that names TRE-03 is
     part of this brief: the reduced costs d are rebuilt from the TRUE costs and the
     multipliers, `d = c − Aᵀy`, never taken from an engine that perturbed its costs; a
     node's bounds are never folded into ρ; a cutoff row holds at points of value at most
     U only under the conditions the report states for the cleaning bounds; row 2's
     "to 1e-9" is not enough on wide columns; and the rest). Where a row and the report
     differ, build what is proved and list the difference first in your report, as an
     open choice with the theorem's name.
  3. `R/verification/lean/RowTolerance.lean` (header) and the report of today's repair
     `/private/tmp/claude-501/s/149215044765/scratchpad/rep-tre2/authors/report.md`:
     `DualProofRow` now has an internal `allowance` (what an admitted point may miss the
     summed row by: Σ|y_i|·(what row i may be missed by) plus the part of cancelled
     columns); `cleaned` and `tightenExtra` pay for it. **A cutoff row is such a sum with
     one more row, the objective row `c·x ≤ U`: its allowance must cover that row too**
     (an incumbent is compared with the cutoff by the search's own rule: read how
     `currentCutoff()` is set from an incumbent's value and what gap or tolerance stands
     between "a point worth having" and U, and say in the report which points your row
     keeps: every point the incumbent rule admits with a value below the cutoff by what
     the search requires). If that needs a claim that is in neither Lean file, the rules'
     stop applies: state the claim in exact arithmetic and stop that step.
  4. The report of today's search repair
     `/private/tmp/claude-501/s/149215044765/scratchpad/rep-tre1/authors/report.md`
     (section "75 (a)"): `CompiledLP.checkedReducedCosts(_:objective:near:missing:)` gives
     a bound and reduced costs of ONE vector of multipliers; `NodeState.checkedBound`.
     Row 3's "y, d from its reduced costs" must be such a pair.
  5. The TRE-02 author's report
     `/private/tmp/claude-501/s/149215044765/scratchpad/tre02/authors/report-tre02.md`
     (how `keepProof`, the pool and the step of TRE-02.7 are built; its open choices).
- **Files of the rows:** `Sources/ZTronLPBranchAndBound/DualProofPool.swift`,
  `NodeLPStrategy.swift`, `TreeSearch.swift`, `SearchTree.swift`,
  `Tests/ZTronLPBranchAndBoundTests/DualProofTests.swift` (the group's tests go into a new
  file `DualProofCutoffTests.swift`, suite `DualProofCutoffTests`, so that the filter
  `DualProofTests` of the rows still names them: say so as an open choice if the filter
  does not match). **Another agent edits `TreeSearch.swift`, `SearchTree.swift` and
  `BranchAndBound.swift` in another copy now (how a refused leaf is closed; the end of the
  search): keep your changes in the two shared files to a few contiguous blocks, put new
  code into `DualProofPool.swift` or a new extension file where a row allows it, and list
  the line ranges of every block per shared file in the report.** Do not touch
  `BranchAndBound.swift`, `Sources/ZTronLPCore`, the simplex target (row 2's `lastDuals`
  for `Simplex` lives in the branch-and-bound target's `NodeLPStrategy.swift`; if it needs
  a `package` accessor of the engine that does not exist, add the smallest one and list
  it).
- **With `search.dualProofs` off nothing changes by one bit** (statuses, objectives,
  nodes, LP iterations on the families the TRE-02 tests use; the pins:
  `DualProofFingerprint.swift`). With it on and no incumbent, nothing of this group runs.
- **A cutoff row must not cut off a point worth having** (the owner's rule on healthy
  cases, and row 6's test): beside row 6 as proved, measure on the 300 mixed models the
  TRE-02 reviews used (their generator is in the review test files
  `Tests/ZTronLPBranchAndBoundTests/ReviewTRE02Step*Tests.swift`) and on 100 pure integer
  models, option on against off: status and objective (every difference is a finding to
  explain against HiGHS at `/opt/homebrew/bin/highs` or enumeration), nodes, LP
  iterations, `proofsAdded` with `usesCutoff`, nodes closed before their LP. Report the
  table. If the cutoff rows close nothing on these families, say so plainly.
- Row 5's deterministic mode: twenty runs identical is the row's test; say what makes the
  order of `addProof` independent of the workers' timing.
- Whole test target before step 1 and after step 6: `ZTronLPBranchAndBoundTests` (about
  260 names fail on purpose now; several read a clock).
- Each of steps 1 to 5 is reviewed alone afterwards from its kit, and the group by a fresh
  reviewer.
- Finding file, if needed: `Tests/ZTronLPBranchAndBoundTests/CutoffProofFindingTests.swift`
  (suite `CutoffProofFindingTests`).
