# Brief: step LU-05.6 (tests only): the all-logical basis and m = 0, for both solves

You write one step of a Swift 6 package (an LP/MILP solver; tests in Swift Testing) in a
scratch copy. **State your exact model id in the first line of your final message.**

- S = `/private/tmp/claude-501/s/642156962994/scratchpad/lu05`,
  PKG = `/private/tmp/claude-501/s/642156962994/scratchpad/lu/pkg` (built in debug; steps
  LU-05.1 to 05.5 are in it: `SparseLU.init(basic:lp:…)`, `solveL`, `ftran`,
  `solveUTranspose`, `btran` in `Sources/ZTronLPNumerics/SparseLU.swift`).
- **Write only** in `PKG/Tests/ZTronLPNumericsTests/SparseLUTests.swift` (add at the end,
  under `// MARK: - LU-05.6: the all-logical basis and the empty basis`), in `S/logs` and
  `S/authors` (scratch probes in `S/authors/scratch6/`). **No source file changes: the step
  is tests.** Never write into `/Users/admin/Documents/ZTronLPOptimizer` (read it freely).
  No git command that changes anything, no download, no sub-agent, no background job,
  nothing in `/tmp`. Do not call `lean`, `lake` or `elan`.
- The row: "**LU-05.6 | Tests only: the all-logical basis and m = 0, for both solves.**
  Done when `theAllLogicalBasisSolvesExactly` (each solve returns the negated right-hand
  side, permuted); `anEmptyBasisSolvesNothing`."
- Read first: `S/authors/report-lu05.md` (the author of steps 1 to 5: the three
  initializers, how a basis is named (`basic:` holds column indices; a logical column of
  row r is which index, and what is its entry: the report and `init(basic:lp:)` say; the
  package's logical columns are −1 entries, which is why the solves return the NEGATED
  right-hand side), which vector is indexed by basis position and which by row, its open
  choices 5, 6, 7 and 10); the helpers of `SparseLUTests.swift` (how the tests of steps 3
  and 5 build an LP and a basis); `S/lean/REPORT.md` (the proofs of the group: **S5: the
  all-logical basis returns the negated right-hand side, permuted, for every pivot
  order**: the theorem your test pins; read its exact statement in
  `/Users/admin/Documents/ZTronLPOptimizer/verification/lean/SparseLUSolves.lean`, search
  "S5").
- What to build, in the test file only:
  1. `theAllLogicalBasisSolvesExactly`: bases made of the logical columns alone, m = 1, 2,
     5, 40 at least, **in the natural order and in shuffled orders of the basis positions**
     (seeded: position p holds the logical of row π(p) for several permutations π,
     the identity among them): `ftran` of b returns, at position p, exactly `−b[π(p)]`;
     `btran` of c returns, at row r, exactly `−c[π⁻¹(r)]`. "Exactly" is bit for bit
     (`==`, and the sign of a zero: say what a zero right-hand side entry comes back as,
     +0 or −0, and pin what the code does; if the two solves differ in that, say so in the
     report: it is not a defect by itself). Right-hand sides with entries of mixed size,
     zeros, a negative zero, the largest finite double, a subnormal. Also: `fillRatio` is
     1 (or what the type says for a basis of logicals: read its doc), no eta holds an
     entry, the pivots are the m logicals; the LP beside the basis has structural columns
     that are NOT in the basis and must not matter (give them entries).
  2. `anEmptyBasisSolvesNothing`: m = 0 through every initializer the type has
     (`init(basic:lp:…)` with an LP without rows, `init(m: 0)`, and the internal one if it
     takes it): no throw, `ftran` and `btran` of an empty vector leave it empty, no trap.
     If an LP without rows cannot be built with the package's types, say how you built
     the nearest thing and what is left out.
  3. Nothing else. No change to an existing test.
- **See each test fail once for the right reason** before it is green: against a stub in
  the TEST (for example the expected vector not negated, or the permutation left out),
  keep the output in `S/logs/LU-05.6-red.log`, then the true expectation, green in
  `S/logs/LU-05.6-green.log`. Do not use `#require` where a test must be seen red in full.
- **Do not bend a test to pass.** If a solve does not return what the row says (a value,
  a sign of zero that the row's "exactly" would call wrong, a trap at m = 0), report it
  with the numbers and leave the row's test red; no repair (no source file is yours).
- Command: `cd PKG && swift test --filter ZTronLPNumericsTests.SparseLUTests` (94 tests
  before you; green at the kit). Then the whole Numerics target once
  (`--filter ZTronLPNumericsTests`, log `S/logs/numerics-after-6.log`): the failing names
  are the twelve expected (`zsh /private/tmp/claude-501/s/894850763072/scratchpad/pre22/names.sh <log>`:
  one of `ReviewLU01Tests`, three of `ReviewLU02Tests`, three of `ReviewLU03Tests`, five
  of `SparseLUFindingTests`) and nothing of yours.
- Kit, on the green tree only:
  `zsh /private/tmp/claude-501/s/149215044765/scratchpad/tools/snap.sh /private/tmp/claude-501/s/642156962994/scratchpad/lu05 /private/tmp/claude-501/s/642156962994/scratchpad/lu/pkg LU-05.6`
  (it must list one file, the test file).
- Clock: a 5-minute package, 8 minutes a hard stop from your first written line to the
  kit; a build that is slow because the machine is loaded (it is: other builds and an iOS
  Simulator of the owner's) is noted with its seconds and does not count. Write
  `S/authors/report-lu05.6.md` (what each test pins, the sign-of-zero facts, the red and
  green counts, what you did not check). **Final message: at most 20 lines**, model id
  first.
