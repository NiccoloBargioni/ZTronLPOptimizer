#!/usr/bin/env python3
"""settle_group.py check|write [root]: the settlement of the closing review of group CUT-21.
1. Sentences corrected (comments only: no code line of these files changes).
2. Three failing tests of the step reviews stated anew, so that they ask for the outcome and
   not for one repair (the closing review's findings 1 and 2), and one comment (finding 11).
3. The green tests that close test gaps (group-gaps.swift, appended to
   MIRCutTests+ReviewGaps.swift) and the open ones as failing tests (group-findings.swift,
   appended to MIRCutReviewFindingTests.swift).
Every `old` must occur exactly once. root defaults to the checkout; the scratch copy can be
given to rehearse."""
import sys, os
mode = sys.argv[1]
R = (sys.argv[2] if len(sys.argv) > 2 else '/Users/admin/Documents/ZTronLPOptimizer').rstrip('/') + '/'
S = os.path.dirname(os.path.abspath(__file__)) + '/'
SRC = 'Sources/ZTronLPBranchAndBound/Cuts/MIRCuts.swift'
CON = 'Sources/ZTronLPBranchAndBound/Constants.swift'
T = 'Tests/ZTronLPBranchAndBoundTests/'
TST, GAP, FND = T + 'MIRCutTests.swift', T + 'MIRCutTests+ReviewGaps.swift', T + 'MIRCutReviewFindingTests.swift'

COMMENTS = {SRC: [
    # finding 9 (a)
    ("""/// (§6.10): one side of a problem row, as `MIRCuts.mirBases(row:lp:)` returns it.
///
/// **Form.** `columns` is strictly ascending (so no column twice), `coefficients[t]` belongs
/// to `columns[t]`, and no coefficient is exactly 0. `mirBases` establishes that, and returns
/// finite coefficients and a finite `rhs`; a base built by hand must keep all of it, because
/// the substitutions read one term per column and take the numbers as finite.
""", """/// (§6.10): one side of a problem row, as `MIRCuts.mirBases(row:lp:)` returns it, or rows
/// added together, as `MIRCuts.aggregate` returns them.
///
/// **Form.** `columns` is strictly ascending (so no column twice), `coefficients[t]` belongs
/// to `columns[t]`, and no coefficient is exactly 0. `mirBases` and `aggregate` establish
/// that, and return finite coefficients and a finite `rhs`; a base built by hand must keep
/// all of it, because the substitutions read one term per column and take the numbers as
/// finite.
"""),
    # finding 9 (b)
    ("""    /// column keeps a residue `δ = a_c + multiplier·r_c`, which is computed here to second
    /// order (`Tableau.addProduct`) and is 0 exactly or of the size of a rounding. A residue
    /// that is not 0 is dropped for a price that a bound of the column pays
""", """    /// column keeps a residue `δ = a_c + multiplier·r_c`, which is computed here to second
    /// order (`Tableau.addProduct`): 0 exactly or of the size of a rounding with the
    /// multiplier of `partner`, and of any size with another multiplier, which is taken as
    /// it comes (what is returned is then the base and the row added together, less the
    /// column and for its price). A residue
    /// that is not 0 is dropped for a price that a bound of the column pays
"""),
    # finding 9 (c)
    ("""    /// A column of the base alone keeps its coefficient, exactly. Where `c_j` is a double it
    /// is stored as it is, also where it is what a rounded multiplier left of a column that
    /// cancels on paper (2⁻⁵³ where −1 met 3 times the double above 1/3): nothing is dropped
    /// for being small, and `columnToCancel` can name such a column next (§13.17,
    /// item 51 (g)). Where it is not, it is stored on a side and the right-hand side
    /// pays (`S1_round_down`, `S2_round_up`, `S3a_price_lower`, `S3b_price_upper`):
""", """    /// A column of the base alone keeps its coefficient, exactly. Where `c_j` is a double
    /// and its product is not below `Tableau.smallestCertifiedProduct`, it is stored as it
    /// is, also where it is what a rounded multiplier left of a column that cancels on paper
    /// (2⁻⁵³ where −1 met 3 times the double above 1/3): nothing is dropped for being small,
    /// and `columnToCancel` can name such a column next (§13.17, item 51 (g)). Where it is no
    /// double, or its product is too small for the remainder to be trusted (it is then
    /// stepped to a side though exact), it is stored on a side and the right-hand side pays
    /// (`S1_round_down`, `S2_round_up`, `S3a_price_lower`, `S3b_price_upper`):
"""),
    # finding 7
    ("""    /// - on a column without a bound: **`nil`** (`S8b_no_upper_bound`,
    ///   `S8c_no_lower_bound`).
    /// A coefficient stored as exactly 0 is left out.
""", """    /// - on a column without a bound: **`nil`** (`S8b_no_upper_bound`,
    ///   `S8c_no_lower_bound`).
    /// The lower bound pays wherever the column has one, whatever that costs: the upper
    /// bound is not asked where it would pay less (§13.17, item 51 (j)).
    /// A coefficient stored as exactly 0 is left out.
"""),
    # finding 9 (d)
    ("""    /// Cost: at most `maxAggregation` + 1 calls of `mirCut`, each on a base that can be as
    /// long as the rows used together; and O(n) for the flags when they are not handed in.
""", """    /// Cost: at most `maxAggregation` + 1 calls of `mirCut`, each on a base that can be as
    /// long as the rows used together; for each row added one `partner`, which builds both
    /// sides of every row that holds the column and reads the slack of one of them, and one
    /// `aggregate`; and O(n) for the flags when they are not handed in.
"""),
], CON: [
    # finding 10
    ("""    /// Protects: the range from being closed for some integer parts and open for others, for
    /// values below 2²⁴ in magnitude.
    static let fractionSlack = 1e-9
""", """    /// Protects: the range from being closed for some integer parts and open for others, for
    /// values below 2²⁴ in magnitude.
    /// Read also by `MIRCuts.startRows` (CUT-21.1), as the unit in which two rows are equally
    /// fractional: a change here reorders the rows that the MIR cuts start from.
    static let fractionSlack = 1e-9
"""),
], TST: [
    # finding 9 (f)
    ("""// Every expected number is worked in the comment of its test, in exact arithmetic; none is
// taken from the functions.
""", """// Every expected number is worked in the comment of its test, in exact arithmetic; none is
// taken from the functions, but for `aggregationCancelsTheColumn`, which takes the side, the
// multiplier and the slacks from `MIRCuts` and checks how they add up at random points.
"""),
    # finding 8
    ("""    /// than 1e-7, whatever the assignment of the integer columns; and a second run returns
    /// the same cuts, number for number.
""", """    /// than 1e-7, whatever the assignment of the integer columns; and a second run returns
    /// the same cuts, number for number. The two runs share a process, and with it the seed
    /// of the hashed collections: an order taken from a `Set` or a `Dictionary` would agree
    /// here and differ from one process to the next. The code takes none (`used` and `vubs`
    /// are only looked up); what would show one are the tests that pin cuts in their order
    /// (`twoAggregationsThroughTheStock`), run after run.
"""),
]}

TESTS = {FND: [
    # finding 11
    ("""    /// times the tolerance, and the row is not started from. The solver's own test of a row
    /// is relative to the size of its terms, and HiGHS takes a slack within its feasibility
    /// tolerance.
""", """    /// times the tolerance, and the row is not started from. The solver's own test of a row
    /// is relative to the size of its terms (§4.3), and the expectation stands on that
    /// alone: HiGHS takes a slack within its feasibility tolerance, which is absolute, and
    /// would pass over this row too.
"""),
    # finding 2, (b)
    ("""    /// of 1e-9 the search branches on a column at 2 + 5e-7 and no row starts from it.
    @Test func aColumnTheSearchBranchesOnIsFractional() {
        let lp = denseMIP(c: [0], rows: [[1]], rl: [-inf], ru: [2], xu: [3], integer: [0])
        let (integrality, value) = (1e-9, 2 + 5e-7)
        // The search's own test of a column (`TreeSearch`), at that tolerance.
        #expect(abs(value - value.rounded()) > integrality)
        #expect(MIRCuts.startRows(lp: lp, x: [value]).map(\\.row) == [0])
    }
""", """    /// of 1e-9 the search branches on a column at 2 + 5e-7 and no row starts from it.
    /// (The closing review, finding 2: with the default tolerance nothing starts there, as
    /// `MIRCutTests.fractionalIsMoreThanTheIntegralityTolerance` has it, so the tolerance is
    /// an argument of what is asked here. The repair hands it over in the one place marked
    /// below.)
    @Test func aColumnTheSearchBranchesOnIsFractional() {
        /// The rows to start from, for a search with the integrality tolerance `integrality`.
        func startRows(_ lp: CompiledLP, x: [Double], integrality: Double) -> [Int] {
            // The repair's place: `startRows` takes no tolerance today.
            MIRCuts.startRows(lp: lp, x: x).map(\\.row)
        }
        let lp = denseMIP(c: [0], rows: [[1]], rl: [-inf], ru: [2], xu: [3], integer: [0])
        let (integrality, value) = (1e-9, 2 + 5e-7)
        // The search's own test of a column (`TreeSearch`), at that tolerance.
        #expect(abs(value - value.rounded()) > integrality)
        #expect(startRows(lp, x: [value], integrality: integrality) == [0])
    }
"""),
    # finding 2, (c)
    ("""    /// (`HighsTransformedLp`: `ubDist` after `getBestVub`) and skips a distance of 0.
    @Test func aColumnOnItsVariableBoundIsNotTheOneToCancel() {
        let lp = denseMIP(
            c: [0, 0, 0, 0], rows: [[1, 0, 2, 1], [1, -3, 0, 0]], rl: [-inf, -inf], ru: [5, 0], xu: [inf, 1, 3, 4],
            integer: [1, 2])
        #expect(MIRCuts.variableUpperBounds(of: lp)[0]?.bound == 3)
        let base = MIRBase(columns: [0, 2, 3], coefficients: [1, 2, 1], rhs: 5)
        #expect(MIRCuts.columnToCancel(base, x: [1.5, 0.5, 1.5, 0.5], lp: lp) == 3)
    }
""", """    /// (`HighsTransformedLp`: `ubDist` after `getBestVub`) and skips a distance of 0.
    /// (The closing review, finding 2: the variable bounds are an argument of what is asked
    /// here, as they are of `mirCut`. The repair hands them over in the one place marked
    /// below, or finds them there.)
    @Test func aColumnOnItsVariableBoundIsNotTheOneToCancel() {
        /// The column to cancel, given the variable upper bounds of the problem.
        func columnToCancel(
            _ base: MIRBase, x: [Double], lp: CompiledLP, vubs: [Int32: (binary: Int32, bound: Double)]
        ) -> Int32? {
            // The repair's place: `columnToCancel` is handed no variable bounds today.
            MIRCuts.columnToCancel(base, x: x, lp: lp)
        }
        let lp = denseMIP(
            c: [0, 0, 0, 0], rows: [[1, 0, 2, 1], [1, -3, 0, 0]], rl: [-inf, -inf], ru: [5, 0], xu: [inf, 1, 3, 4],
            integer: [1, 2])
        let vubs = MIRCuts.variableUpperBounds(of: lp)
        #expect(vubs[0]?.bound == 3)
        let base = MIRBase(columns: [0, 2, 3], coefficients: [1, 2, 1], rhs: 5)
        #expect(columnToCancel(base, x: [1.5, 0.5, 1.5, 0.5], lp: lp, vubs: vubs) == 3)
    }
"""),
    # finding 1, (g)
    ("""    /// (0.5, 5, 4.75, 9.75). x₁ is cancelled with the multiplier above 1/3, x₂ keeps 2⁻⁵³,
    /// and the next column to cancel is w, 0.25 from its bound: in exact arithmetic x₂ is
    /// gone. HiGHS drops a coefficient below 1e-9 from the aggregate.
""", """    /// (0.5, 5, 4.75, 9.75). x₁ is cancelled with the multiplier above 1/3, x₂ keeps 2⁻⁵³
    /// and is named next; in exact arithmetic x₂ is gone, the aggregate is `z − w ≤ −9.25`,
    /// and the next column to cancel is w, 0.25 from its bound. HiGHS drops a coefficient
    /// below 1e-9 from the aggregate. (The closing review, finding 1: the test asks for the
    /// next column alone, which every repair gives: the residue dropped for its price, passed
    /// over, or never left.)
"""),
    ("""        let found = try #require(MIRCuts.partner(for: 1, in: base, used: [0], x: x, lp: lp))
        #expect(found.row == 1 && found.multiplier == (1.0 / 3).nextUp)
        let next = try #require(MIRCuts.aggregate(base, row: 1, multiplier: found.multiplier, cancelling: 1, lp: lp))
        #expect(next.columns == [0, 2, 3] && next.coefficients[1] == 0x1p-53)
        #expect(MIRCuts.columnToCancel(next, x: x, lp: lp) == 3)
""", """        let found = try #require(MIRCuts.partner(for: 1, in: base, used: [0], x: x, lp: lp))
        #expect(found.row == 1)
        let next = try #require(MIRCuts.aggregate(base, row: 1, multiplier: found.multiplier, cancelling: 1, lp: lp))
        #expect(MIRCuts.columnToCancel(next, x: x, lp: lp) == 3)
"""),
]}

APPEND = [(GAP, S + 'group-gaps.swift', 'aResidueOfUnknownSignIsPaidAtTheLargerBound'),
          (FND, S + 'group-findings.swift', 'theCheaperBoundPaysForWhatIsRounded')]

ok = True
texts = {}
def load(path):
    if path not in texts: texts[path] = open(R + path).read()
    return texts[path]
for path, edits in COMMENTS.items():
    text = load(path)
    code_before = [l for l in text.splitlines() if not l.strip().startswith('//')]
    for old, new in edits:
        n = text.count(old)
        if n != 1: print(path, ': found', n, 'times:', old.splitlines()[0][:70]); ok = False
        text = text.replace(old, new)
        long = [l for l in new.splitlines() if len(l) > 100]
        if long: print(path, ': a line over 100 columns:', long[0][:60]); ok = False
    if code_before != [l for l in text.splitlines() if not l.strip().startswith('//')]:
        print(path, ': a code line changed'); ok = False
    texts[path] = text
    print(path, ':', len(edits), 'passages of comments')
for path, edits in TESTS.items():
    text = load(path)
    for old, new in edits:
        n = text.count(old)
        if n != 1: print(path, ': found', n, 'times:', old.splitlines()[0][:70]); ok = False
        text = text.replace(old, new)
    texts[path] = text
    print(path, ':', len(edits), 'passages of tests')
for path, block, first in APPEND:
    text = load(path)
    add = open(block).read()
    if first in text: print(path, ': already holds', first); ok = False; continue
    if not text.endswith('}\n'): print(path, ': does not end with a closing brace'); ok = False
    texts[path] = text[:-2] + add.rstrip('\n') + '\n}\n'
    print(path, ':', add.count('@Test func'), 'tests appended,', len(add.splitlines()), 'lines')
if mode == 'write' and ok:
    for path, text in texts.items(): open(R + path, 'w').write(text)
    print('written:', len(texts), 'files')
sys.exit(0 if ok else 1)
