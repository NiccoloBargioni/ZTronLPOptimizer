# Brief: group DEF-05 (D5: the optimum through presolve; the escape check), steps 1 to 7

Read `/private/tmp/claude-501/s/149215044765/scratchpad/briefs/RULES-author.md` first: it is
part of this brief.

- GROUP = `DEF-05`. PKG = `/private/tmp/claude-501/s/642156962994/scratchpad/spx/pkg` (the
  repository's state of 2026-12-23, 12:45 UTC: DEF-00's defense log, DEF-04's final check
  in the search and the portfolio, today's repairs in the search and the dual simplex; its
  build folder is of an older state: the first `swift build --build-tests` rebuilds much
  and is not on a step's clock; log `S/logs/build0.log`, say the seconds),
  S = `/private/tmp/claude-501/s/149215044765/scratchpad/def05`.
- Read: `R/SPECIFICATION-v0.2.md`: the rows under "##### DEF-05" (line 5630) with the
  group's note, design §13.5 (line 5947) and §13.0, the rules §7.2 (P2 to P8), §7.3 (M1 to
  M4), §7.7 to §7.9; the rows of DEF-00 and DEF-04.9; `NOTES.md` on the presolve groups
  (PRE-22, PRE-23, MPR-01 to MPR-04) and on Feasibility Jump (FJ-04);
  `PKG/Sources/ZTronLPCore/Model/Presolve.swift`, `PresolveWorkspace.swift` and the
  `PresolveRules+*.swift` files as they are (how a firing is recorded, what
  `removedValue` holds for each rule); `PKG/Sources/ZTronLPBranchAndBound/BranchAndBound.swift`
  (`search`, `rootPresolve`, the block of the final check).
- **The mathematics is proved, and it overrules the rows.**
  `R/verification/lean/PresolveAudit.lean` (compiled clean; its header lists what is
  refuted) and its report
  `R/verification/implementation/handoff/redgreen-def-05/lean/REPORT.md`: **section 4,
  "What the Swift author must do differently from the rows", thirteen numbered points, is
  part of this brief.** In short: the audit as the rows word it accuses a sound rule once
  a sound second-class rule (P4 as a bound change, P8) has moved the optimum away from the
  reference, and it misses a wrong fixing wherever the rows have room. Build the moving
  audit (the report's design (b)): the value compared when a first-class rule removes a
  column (the empty column exempt and its entry set), the audit point moved by P4 and P8
  as the report says and checked for feasibility AND value after second-class firings
  too, a check after every single firing, `removedValue` not read where it is a
  placeholder, the reference checked integer-feasible on the problem as given first, the
  allowance of a bound taken from a row as `A6_implied_bound` gives it (not "tolerance ×
  terms"), the end check with `gap.slack(for: z)` plus the reference's own miss and only
  for a proved optimum, the escape check's row strictly beyond `slack(z)` and its point
  judged by its own value and misses on the problem as given, and the re-solve with the
  `keepsAnOptimum` rules taken out, not only the mode changed. **Each of these is a
  difference from a row: list every one first in the report, with the row's words, what
  you built and the theorem's real name (grep it in the file before you cite it).** Where
  a row's test cannot hold with the true design, build the test that states the true
  claim and say which row test it replaces; the two tests of the report's point 13 are
  yours to add.
- Row 1's two sets: §13.5 puts "fixed and empty columns" in the first class; the proof
  puts the empty column with the first class for the check only (point 2). State the two
  sets you build member by member against `Rules.all` and `Rules.milp`.
- **The owner's rule on a safety check applies to every part of this group**: the audit,
  the end check and the escape check must not fail a healthy run. Rows 2, 4 and 7 give the
  clean-run tests (100 planted instances, 20 models without the hook, 50 small MILPs with
  `.reduce`): besides them, run the audit with the true optimum as the reference on every
  model of the presolve round-trip tests that has one and report how many firings were
  checked, how many moved the point, and the largest miss against its allowance.
- The reference solution: `context.referenceSolution` and `context.audit` exist since
  DEF-00 (read how `.presolve` is asked); the review of DEF-00 found that `.reduce` hands
  on a reference **in the wrong columns** to a nested solve
  (`ReviewDEF00GroupTests.theReferenceFitsTheProblemItIsHandedOnWith`, red in PKG): your
  audit takes the reference in the columns of the problem as given; say how you make
  sure, and whether that test turns green by your work (do not edit it).
- The final check of DEF-04.9 (`FinalCheck.swift`) is in PKG as built; a repair of its
  rule (it refuses some healthy answers today) is under way in another copy and changes
  that file only: do not edit `FinalCheck.swift`, and do not rest a test on the exact
  edge of its tolerance. The re-solve of row 6 passes through it like any answer.
- **Other agents are changing `Presolve.swift`, `PresolveWorkspace.swift`,
  `PresolveRules+*.swift` (the doubleton rules), `BranchAndBound.swift` (its last block
  and the final check's call), `TreeSearch.swift` and `SearchTree.swift` in other copies
  right now; your work is merged with theirs line by line afterwards.** So: new code in
  new files wherever it can live there (`Sources/ZTronLPCore/Model/PresolveAudit.swift`
  for the audit point, its moves and checks, as an extension; `EscapeCheck.swift` as the
  row says), and in the existing files only the smallest hunks (the option, the stored
  point, one call after a firing, one block in `search`); no reformatting, no moved code.
  List the line ranges of your hunks in the existing files in the report.
- Row 5 needs `CompiledLP.appendingRows` (CUT-01, done) and `FeasibilityJump.search`
  (FJ-04, done): read their documented contracts; the escape check runs on the problem as
  given, never on the reduced one.
- Tests: `Tests/ZTronLPCoreTests/PresolveAuditTests.swift` (new),
  `Tests/ZTronLPBranchAndBoundTests/EscapeCheckTests.swift` (new). Whole targets before
  step 1 and after step 7: `ZTronLPCoreTests`, and of `ZTronLPBranchAndBoundTests` the
  filter `EscapeCheck|FinalCheck|DefenseRecord|ReviewDEF00|Presolve|RoundTrip|Reduce|ReviewDEF04Step9`
  (the whole target takes too long on this machine today; say so in the report).
- With the audit not asked and no reference given, nothing changes by one bit in a solve
  that does not use `.reduce`; with `.reduce` the escape check is new work in the default
  of that mode: row 7 bounds it (a tenth of Feasibility Jump's budget) and asks twenty
  identical deterministic runs. Report its cost on the 50 models (work units and seconds).
- Each of steps 1 to 6 is reviewed alone afterwards from its kit, and the group by a fresh
  reviewer.
- Finding file, if needed: `Tests/ZTronLPCoreTests/PresolveAuditFindingTests.swift`.
