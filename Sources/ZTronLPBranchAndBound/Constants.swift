// The named constants of the ZTronLPBranchAndBound target (specification v0.2 §13.14, DEF-14), in
// one place, each with what it protects. The names the code uses (`Cut.gomoryRelaxation`,
// `IncumbentRule.roundoff`, …) read their values from here; their own comments say how they are
// used. These are the ones DEF-14.4 and DEF-14.5 found; the group's review found
// `Cut.exactProductFloor` (2⁻⁹¹⁸, `Cuts/Cut.swift`) left out, and it is still where it was. A
// `Protects:` line that the code's own comments do not state is marked as an inference.
//
// `Scripts/lint.sh` allows a floating literal with a negative exponent (`1e-9`) in `Sources/` only
// in a file named `Constants.swift`, in a file-scope `struct Tolerances` or `extension Tolerances`,
// or as many times per file as `Scripts/tolerance-allowlist.txt` still lists. The allowlist only
// shrinks: its write mode refuses to grow it.

enum BranchAndBoundConstants {
    // MARK: - Incumbents and cutoffs

    /// `IncumbentRule.roundoff`: the allowance for rounding, relative to the magnitudes a value
    /// is computed from: 1e4 units in the last place, 2.2e-12.
    /// Protects: a feasible point with large values from being refused for the rounding of
    /// A·x or of the LP solve behind it, while staying below one unit of integer data up to
    /// 4.5e11.
    ///
    /// A row whose columns are all integer columns has an allowance of its own instead: how a side is read
    /// (`IntegerRow.reading`) and what the row's own sum can round by (`IntegerRow.rounding`). In a row with
    /// continuous columns too this stands for a point as it is, and the search asks beside it what its whole values
    /// leave to them (`IncumbentRule.takes`, `TreeSearch.uncompletedRows`).
    static let roundoff = 1e4 * Double.ulpOfOne

    /// `IntegerRow.rounding`: the units in the last place, one for each entry of the row and these
    /// beside them, that rounding may explain of a point's miss of an integer row, relative to the
    /// sizes of the row's terms: 2. The sum of t terms is off by t halves of a unit, and so is a side
    /// that was computed as such a sum: together one unit for each entry. The two are for the
    /// coefficients and the side as typed, and for the rounding of the sizes and of the limit
    /// itself (`verification/lean/WholeRows.lean`, `the_units_cover`, up to 2²⁵ entries).
    /// Protects: a point of the model with coefficients like 0.1 from being refused for the rounding
    /// of A·x, while a point that is beyond a side by more than that is refused.
    static let integerRowUnits = 2.0

    /// `IntegerRow.rounding`: 2⁵³, below which a double holds every whole number: a sum of whole
    /// terms whose sizes add up to less does not round (`verification/lean/WholeRows.lean`,
    /// `a_whole_sum_is_exact`), and a point of a row of whole numbers is allowed nothing for it.
    /// Protects: a model in whole numbers from a point one unit beyond a side of 1e12, which 1e4
    /// units in the last place would let pass.
    static let exactWholeNumbers = 9_007_199_254_740_992.0

    /// `IntegerRow.step`: the largest power of ten that is tried to make the coefficients of a row
    /// whole, 10⁶, as in rule M3 of the presolve (specification v0.2 §7.3).
    /// Protects: the search from looking for a common step in coefficients that have none.
    static let integerRowLargestScale = 1e6

    /// `TreeSearch.goesOn(with:)`: how many splits of a column without a bound on one side a search
    /// makes because a row with integer columns refuses the points of its leaves: 10,000. The number
    /// is chosen, not derived. The splits of a column with two bounds are not counted: they end.
    /// Protects: a solve without a limit from such splits without an end. The branching of a search
    /// over columns without bounds need not end either, and this does not limit it.
    static let integerRowSplitsWithoutEnd = 10_000

    /// `FinalCheck.refusal`: how far the objective an answer reports may be from the problem's
    /// objective at the returned point, summed again with compensated summation, relative to
    /// the larger of 1 and the reported value: one part in a billion (specification v0.2 §13.4).
    /// Protects: the caller from an objective of another point, or of another problem (a
    /// constant lost, a sign turned), while the rounding of an ordinary sum passes. It is not
    /// enough for a sum whose terms cancel: that has the limit below.
    ///
    /// `TreeSearch.reaches`: also how far below a slack cutoff the checked bound of a node that
    /// the engine ended there may be and still be at it, relative to max(1, |cutoff|).
    /// Protects: a search that closed every node within its gap from being called unproven for a
    /// bound a few units in the last place short.
    static let finalCheckObjective = 1e-9

    /// `FinalCheck.plainSumRounding`: the units of 2⁻⁵³, one for each column and these beside
    /// them, that the rounding of a reported objective may explain, relative to the sizes of
    /// its terms: 4. One is the constant's, in γ_(n+1), the standard bound of a plain sum of n
    /// products and a constant (Higham, Accuracy and Stability of Numerical Algorithms, §3.1
    /// and §4.2); three pay for the compensated sum it is compared with and for the rounding of
    /// the limit itself (`verification/lean/FinalCheckAcceptance.lean`,
    /// `plain_sum_is_never_refused`).
    /// Protects: a correct answer whose costs cancel from being refused for the rounding of its
    /// own objective.
    static let finalCheckObjectiveUnits = 4.0

    /// `FinalCheck.isAcceptedByTheChecker`: how far a value may be outside a bound `b`,
    /// relative to max(1, |b|), and an integer column from a whole number: the 1e-6 of the
    /// independent checker (`TOLERANCE` in `Scripts/miplib/check_solution.py`, specification
    /// v0.2 §13.4) less one part in a million. The rounding of the comparison takes less than a
    /// thousandth of that part, so the test stays on the strict side of the checker's
    /// (`verification/lean/FinalCheckAcceptance.lean`, `accepted_lower`, `accepted_upper`).
    /// Protects: an answer the checker accepts from being refused because the search's own
    /// rule, 1e-7 absolute, does not admit it, and the caller from a point the checker rejects.
    static let finalCheckAcceptance = 0.999999e-6

    /// `BranchAndBound.nothingBetterPassesTheFinalCheck` and `bestAdmitted`: how many nodes the second
    /// search may take, in nodes of the first, which found the point that it tries to beat.
    /// Protects: a solve that has its answer from a second search without an end. That search
    /// starts with the cutoff the first one ended with, and is seldom longer; the number is
    /// chosen, not derived.
    static let widerSearchFactor = 4

    /// The same, at least: a search that ended in a few nodes.
    /// Protects: the word "optimal" of a small model, whose second search may branch where the
    /// first did not. The number is chosen, not derived.
    static let widerSearchNodes = 100

    /// `TreeSearch.offerFromInside`: how far the sides of a leaf stand out, as shares of what the
    /// rule for incumbents allows (and its columns, as shares of `rootEndsReach`), where its point is
    /// looked for that an engine put beyond all of it.
    /// Protects: a point that the rule takes from being lost to the engine's own tolerance. The first
    /// leaves a twentieth, 5e-9 of a unit, six times that tolerance in the units of `insideUnits`; the
    /// second is for an engine that does worse. The numbers are chosen, not derived.
    static let insideShares = [0.95, 0.5]

    /// The same solve: the factor on every bound and side, a power of two, so that none of them is
    /// rounded by it. An absolute tolerance of 1e-7 is worth 7.8e-10 of the leaf's own units then.
    /// Protects: as `insideShares`. A larger one would bring large values nearer to where a double
    /// has no place left for 1e-7.
    static let insideUnits = 128.0

    /// `RootEnds`: how far beyond the ends that the rows of the problem as given leave a column at the root a
    /// point of the rule for incumbents may lie, to be one that `.optimal` speaks of: absolute, in the
    /// column's own units.
    /// Protects: a right optimum from an admitted point that no solver calls one of the model, and an
    /// admitted optimum from being left out. It is HiGHS 1.16.1's own line, which takes a whole number
    /// 0.99e-6 beyond an end and refuses one at 1.01e-6 (ends of 1, 2, 20 and 200), and the models that
    /// draw it leave room on both sides: the better points that a second search finds on 2,200 planted and
    /// hostile models lie at most 6.6e-7 beyond the ends, and those that beat the optimum of the models of
    /// §13.17, items 92 and 100, from 9.95e-4 on (203 of the 2,184 siblings of seed 1305) up to 3.75 (seed
    /// 29680). That gap is one of these models and of no law: a model can be made for any distance between,
    /// as those of `RootEndsTests` are, and 79 of the 1,000 points that the planted models are built around
    /// lie beyond 1e-6 themselves (none of them beats an answer).
    static let rootEndsReach = 1e-6

    /// `RootEnds`: the smallest step of an end after which the rows of its column are asked again, and the
    /// most that an end may cross its column's other one by and be taken to meet it.
    /// Protects: a search from a run that goes on for ever by less each time, and the ends behind a column
    /// that two rows put a last place apart from being read `rootEndsReach` too far out. A thousandth of
    /// that; chosen, not derived.
    static let rootEndsStep = 1e-9

    /// `RootEnds`: how many sweeps over the nonzeros it may take.
    /// Protects: as `rootEndsStep`, where the steps stay large. The two chains of §13.17, item 100, take 6.0
    /// and 4.4 sweeps, and 2,200 planted and hostile models 4.5 in the mean; 200 of those end at this
    /// limit. The number is chosen, not derived.
    static let rootEndsSweeps = 16

    /// `FinalCheck.furthestMiss`, `FinalCheck.isBelow`: the 1e-6 of the independent checker itself
    /// (`TOLERANCE` in `Scripts/miplib/check_solution.py`, specification v0.2 §13.4), for what a
    /// record says a point may miss, and for how far a proof may stay below an objective. No
    /// point is judged by it: that is `finalCheckAcceptance`, a hair less.
    /// Protects: the reader of a record from a limit that is not the checker's, and the answer from
    /// an optimum that the engine's own multipliers contradict.
    static let checkerTolerance = 1e-6

    /// `BranchAndBound.costLatticeTolerance`: how far a cost may be from a multiple of the
    /// objective step, relative to the cost at the scale tested: 8 units in the last place.
    /// Protects: the cutoff by a whole objective step from being taken on costs that are not
    /// on the lattice up to rounding.
    static let costLatticeTolerance = 8 * Double.ulpOfOne

    // MARK: - Propagation at the nodes (specification v0.2 §8.8)

    /// `BranchAndBound.propagateRoot` and the propagation of a node: the work one call of
    /// `LinearPropagator.propagate(workLimit:)` may do in the search, in passes over the matrix
    /// of the searched problem (`workLimit: 10·nnz`).
    /// Protects: the search from a propagation without end on rows that move a bound by one
    /// unit a pass (the creeping `LinearPropagator.propagate` describes), and a node from
    /// costing more than a fixed number of passes before its LP.
    static let nodePropagationWorkFactor = 10

    // MARK: - Dual proofs (specification v0.2 §8.9)

    /// `DualProofRow.cleaned`: a coefficient below this fraction of the row's largest, in
    /// absolute value, is dropped and its largest value moved into the constant.
    /// Protects: the propagation of a pooled row from a term that is rounding noise of the
    /// sum `Aᵀy` and whose bound would be read as if it carried information. The number of
    /// row CUT-03.4; that it suits a row of a ray is an inference.
    static let dualProofDropRatio = 1e-12

    /// `DualProofRow.cleaned`: a row with at most this many terms is never refused for its
    /// length.
    /// Protects: small problems, on which n / `dualProofSupportDivisor` is a handful of
    /// columns, from keeping no row at all. The number of §8.9.
    static let dualProofSupportFloor = 50

    /// `DualProofRow.cleaned`: a row with more terms than the number of structural columns
    /// divided by this (and more than `dualProofSupportFloor`) is refused.
    /// Protects: a node from paying, for every pooled row, a pass over a fifth of the
    /// columns; a dense aggregate also tightens little. The number of §8.9.
    static let dualProofSupportDivisor = 5

    /// `DualProofRow.cleaned`: a row whose largest coefficient is more than this many times
    /// its smallest, in absolute value, is refused.
    /// Protects: the bounds a propagation derives from a row in which the small terms are
    /// below the rounding of the large ones. The number of §8.9; a judgement, not a proof.
    static let dualProofMaximumSpan = 1e8

    /// `DualProofRow.cleaned`: the constant of a kept row falls by this times
    /// (1 + |constant|), or by the rounding of its coefficients where that is more
    /// (`dualProofCoefficientRounding`).
    /// Protects: a feasible point from a row whose constant is a rounded sum; the relaxation
    /// is far above one rounding of it and keeps the row valid (`DualProofs.lean`,
    /// `R4b_relaxation`). The number of §8.9. It does not cover rows that are satisfied only
    /// within the feasibility tolerance: that is `DualProofRow.allowance`.
    static let dualProofRelaxation = 1e-9

    /// `DualProofRow.cleaned`: the share of Σ|a|·M, over the kept terms with M the larger
    /// absolute value of a column's bounds, by which the constant falls at least: 2⁻⁵², twice
    /// the rounding of a coefficient.
    /// Protects: a feasible point with large values from a row whose large terms cancel, so
    /// that its constant is small and says nothing of the rounding of its coefficients
    /// (`RowTolerance.lean`, `T5_relative`, `T6_larger_pays_for_both`).
    static let dualProofCoefficientRounding = Double.ulpOfOne

    /// `DualProofRow.fromCutoff`: a coefficient d_j = c_j − Σ a_ij·y_i of at most this many
    /// units of 2⁻⁵² of |c_j| + Σ|a_ij·y_i|, over all rows, is nothing but rounding.
    /// Protects: the row of a node from the −1e-17 that is left of a basic column, which has
    /// no least value where the column has no bound; and a coefficient that says something
    /// from being taken for that. Measured on 114 LPs of up to 3,600 columns (MIPLIB, netlib and
    /// drawn ones, at the optimum and at a cutoff): the rounding of 6,000 basic columns was at
    /// most 166 units, the smallest reduced cost that is none was above 10¹⁰, and nothing lay
    /// between. Not a matter of validity: whatever leaves the row is paid for.
    static let dualProofRoundingUnits = 1_024.0

    /// `DualProofRow.fromRay`, `DualProofRow.fromCutoff`: the largest absolute value of a
    /// column for which the part of it that cancels in the sum of the rows is paid for:
    /// 2·`roundoff`·10⁶ = 4.4e-6 for each unit of coefficient that cancels. In a row of the
    /// cutoff a column without a bound is paid for at less where the rows or the cutoff bound
    /// it (`fromCutoff`).
    /// Protects: a row from losing its strength to a column that is not in it any more and
    /// has a very large bound or none (at 10⁹ a unit would cost 4.4e-3). A judgement: up to
    /// it no row stopped closing a box on the reviews' models or on 36 small MIPLIB 2017
    /// instances, outside a family built at the edge of the tolerance. A point with larger
    /// values in such a column can be lost where only the allowance for rounding of
    /// `IncumbentRule` admits it.
    static let dualProofCancelledReach = 1e6

    /// `DualProofRow.fromCutoff`: what the bound the cutoff implies for a column that lacks one
    /// may cost the row, against 1 + |constant|, before `dualProofCancelledReach` is taken in
    /// its place.
    /// Protects: a row from losing its strength to a bound that is there and says little: of a
    /// column whose cost is tiny beside the terms that cancel in it, or behind the cost of a
    /// column with a very wide range. A judgement: a hundredth of the default relative gap.
    static let dualProofAffordablePayment = 1e-6

    /// `DualProofPool.capacity`: the rows a pool holds at most.
    /// Protects: a node from a pass over more rows than this before its LP, and the copy a
    /// worker takes of the pool from growing with the length of the search. The number of
    /// §8.9, until DEF-06 supplies it.
    static let dualProofPoolCapacity = 1_000

    /// `DualProofPool.idleLimit`: the nodes after which a row that has tightened no bound and
    /// closed no node leaves the pool (§8.9; the ageing is row TRE-03.5's).
    /// Protects: the pool from rows of a part of the tree the search has left. The number of
    /// §8.9, until DEF-06 supplies it.
    static let dualProofIdleLimit = 500

    /// `SearchTree`: the pool's idle rows are let go (`DualProofPool.age(now:)`) at every this
    /// many nodes the tree hands out (§8.9; row TRE-03.5).
    /// Protects: every node handed out from a pass over the pool's rows. A row that has been
    /// idle for `dualProofIdleLimit` nodes stays up to this many more. The number of the row.
    static let dualProofAgeingInterval = 100

    /// `DualProofPool.add`: two rows on the same columns are one row when, each divided by
    /// its largest coefficient in absolute value, their coefficients differ by at most this
    /// and their constants by at most this times the larger of 1 and their sizes.
    /// Protects: the pool from one slot for every node that finds the same combination of
    /// rows again, with multipliers that differ in their last digits or by a factor. The
    /// number of row TRE-02.4.
    static let dualProofDuplicateTolerance = 1e-9

    // MARK: - Strong branching

    /// `TreeSearch.probeIterationLimit`: the simplex iterations of one strong-branching probe
    /// (§9.5).
    /// Protects: a node from spending without bound on its probes.
    static let probeIterationLimit = 50

    /// `TreeSearch.maxProbedCandidates`: the unreliable candidates strong-branched at one node.
    /// Protects: as `probeIterationLimit`, over the candidates of a node.
    static let maxProbedCandidates = 8

    // MARK: - Gomory cuts (§6.5)

    /// `GomoryCuts.minFraction`: the smallest fraction f₀ of a row's right-hand side a cut is
    /// derived from.
    /// Protects: a cut from rounding errors of its row multiplied by more than 100, and from a
    /// right-hand side that is an integer with noise on it.
    static let minFraction = 0.01

    /// `GomoryCuts.maxFraction`: the largest such fraction.
    /// Protects: the same at the other end, where coefficients are divided by 1 − f₀.
    static let maxFraction = 0.99

    /// `GomoryCuts.fractionSlack`: the allowance with which the ends of [minFraction,
    /// maxFraction] are compared. Not a tolerance of §6.5.
    /// Protects: the range from being closed for some integer parts and open for others, for
    /// values below 2²⁴ in magnitude.
    /// Read also by `MIRCuts.startRows` (CUT-21.1), as the unit in which two rows are equally
    /// fractional: a change here reorders the rows that the MIR cuts start from.
    static let fractionSlack = 1e-9

    /// `GomoryCuts.termFloor`: the fraction of the largest coefficient of a Gomory cut's row
    /// below which a term is dropped, raised to that fraction or, on a structural column
    /// without a range, left to §6.7 (§6.5 step 3, "small terms"): 2 / `maxDynamism`, which
    /// is fl(2 / 1e6), a little below 2e-6.
    /// Protects: a cut from being rejected for the spread of its coefficients (§6.7) on the
    /// account of its noise terms, those of the basic columns, which are 1e-16 of the
    /// others: after the small terms every coefficient is at this fraction of the largest,
    /// rounded to nearest, or above, but those of structural columns without a range, which
    /// keep their own and are settled by §6.7 after the logicals are substituted (CUT-06).
    /// Over the others the largest is a little more than 5e5 times the smallest, about half
    /// of `maxDynamism`.
    static let termFloor = 2 / maxDynamism

    // MARK: - Cuts (§6.7)

    /// `Cut.floorRatio`: the fraction of a cut's largest coefficient magnitude below which a
    /// coefficient is dropped or raised to that fraction (§6.7): 2 / `maxDynamism`, which is
    /// fl(2 / 1e6), a little below 2e-6. The number of `termFloor`, used on the cut in the
    /// space of the structural columns.
    /// Protects: a cut from being rejected for the spread of its coefficients on the account
    /// of a small one, and the LP from a row whose entries span more than `maxDynamism`:
    /// after the cleaning the largest coefficient is a little more than 5e5 times the
    /// smallest, about half of `maxDynamism`.
    static let floorRatio = 2 / maxDynamism

    /// `Cut.maxDynamism`: the largest ratio of a cut's largest to its smallest coefficient
    /// magnitude.
    /// Protects: the basis from the ill-conditioning of a row with that spread.
    static let maxDynamism = 1e6

    /// `Cut.gomoryRelaxation`: how much the right-hand side of a Gomory cut is lowered, times
    /// 1 + |lower|.
    /// Protects: an integer point on the cut's boundary from being cut off by the rounding of
    /// a factorized basis.
    static let gomoryRelaxation = 1e-9

    /// `Cut.supportFloor`: a cut may have max(supportFloor, n / 2) terms.
    /// Protects: later factorizations and pricing passes from cuts denser than they gain.
    static let supportFloor = 100

    // MARK: - Knapsack cover cuts (§6.6)

    /// `KnapsackCoverCuts.minViolation`: what a cover cut's violation at the point it is
    /// separated from, `lower − a·x*`, must exceed for the cut to be kept (§6.6 step 3).
    /// Protects: a round from keeping a cover cut that the point violates by no more than
    /// the feasibility tolerance of the LP solve behind it, which the next solve would not
    /// have to repair (an inference: §6.6 gives the number and not its reason).
    static let coverMinViolation = 1e-6

    /// `KnapsackCoverCuts.oracleFeasibility`: f₀, the feasibility tolerance of the enumeration
    /// oracle of the tests (`IntegerEnumeration.feasibilityTolerance`, which a test holds it
    /// equal to): a column within 1e-9 of its bounds, a row within 1e-9·max(1, Σ|a·x|, |bound|).
    /// Protects: a cover cut from removing a point that oracle lists; with the search's own
    /// tolerances it makes the margin of the admitted knapsack row (`T10e_oracle`, for the
    /// rule as it is computed, then `T8_oracle` of `verification/lean/KnapsackTolerance.lean`).
    static let coverOracleFeasibility = 1e-9

    // MARK: - Mixed-integer rounding cuts (§6.10)

    /// `MIRCuts.vubTightness`: how near to its variable upper bound `u·y` a continuous column
    /// must be at the point, in absolute value, for that bound to be the one it is measured
    /// from in the bound substitution (§6.10 step 1, "tight at x*").
    /// Protects: nothing of a cut's validity, which holds for either bound; it decides which
    /// columns are substituted through their binary: those within this distance of `u·y`, in
    /// the column's own unit. It is not the tolerance of the LP solve behind the point: a row
    /// missed by τ puts the column τ over the size of its coefficient from `u·y`, and where
    /// `u·y` is above 2³³ one unit in the last place is more than this number. A column that
    /// misses the test is measured from a simple bound, which costs the cut strength alone.
    /// (§6.10 gives the number and not its reason.)
    static let mirVubTightness = 1e-6

    /// `MIRCuts.minFraction` and `MIRCuts.maxFraction`: the window of the fraction f of
    /// `b′/δ` in which a row is rounded for the divisor δ, `mirMinFraction ≤ f ≤
    /// mirMaxFraction` (§6.10 step 3).
    /// Protects: nothing of a cut's validity, which holds for every f in [0, 1); the numbers
    /// of the cut at the two ends of the formula (an inference: §6.10 gives the window and
    /// not its reason). The coefficients are divided by `1 − f`: within the window by 0.05
    /// at least, so that a cut's coefficients are at most 20 times those of the row divided
    /// by δ and what that row carries of rounding grows by no more; nearer to 1 they grow
    /// without bound. Near 0 the cut takes at most f off the right-hand side.
    static let mirMinFraction = 0.05
    static let mirMaxFraction = 0.95

    /// `MIRCuts.maxDivisors`: the most divisors a row is rounded for before the parts of the
    /// best one (§6.10 step 4).
    /// Protects: the time of a row. Each divisor is one rounding of the whole row, and the
    /// complementation pass asks for the list once per integer term strictly between its
    /// bounds.
    static let mirMaxDivisors = 6

    /// `MIRCuts.divisorTolerance`: how far two coefficients may be apart, relative to the
    /// larger, and be one divisor (§6.10 step 4, "distinct").
    /// Protects: the list of at most `mirMaxDivisors` from holding one divisor several times
    /// in coefficients that differ by rounding alone, each of which would give the same row
    /// again (an inference: the specification's row gives the number and not its reason).
    static let mirDivisorTolerance = 1e-9

    /// `MIRCuts.halvings`: what the best divisor is divided by for three rows more (§6.10
    /// step 4).
    /// Protects: nothing; it is the rule. A divisor that is a part of a coefficient makes
    /// that coefficient a whole number of divisors and can leave the right-hand side a
    /// fraction where the divisor itself left it none.
    static let mirHalvings: [Double] = [2, 4, 8]

    /// `MIRCuts.complementationGain`: by how much, in absolute value, the efficacy of the
    /// best rounding must rise for an integer term to stay complemented the other way (§6.10
    /// step 4).
    /// Protects: the pass from keeping a change for the rounding of an efficacy, which is a
    /// quotient computed to nearest: a term complemented either way can give the same cut,
    /// and two computations of its efficacy can differ in the last place (an inference: the
    /// specification's row gives the number and not its reason).
    static let mirComplementationGain = 1e-9

    /// `MIRCuts.rowTightness`: how much slack a side of a row may have at the point, relative
    /// to `max(1, |rhs|)`, and count as tight: for the rows an aggregation starts from and
    /// for the rows it adds (§6.10, "Aggregation").
    /// Protects: nothing of a cut's validity (a sum of rows of the problem holds whether they
    /// are tight or not); the search for a violated cut from rows that the point has slack
    /// on, whose aggregate has that slack too and is the harder to violate for it (an
    /// inference: §6.10 has "tight at x*" and the specification's rows give the number and
    /// not its reason). It is relative to the right-hand side alone: a row whose terms are
    /// large beside its side is read more strictly than the solver that produced the point
    /// reads it.
    static let mirRowTightness = 1e-6

    /// `MIRCuts.minFractionality`: how far from an integer the value of an integer column
    /// must be at the point for a row that holds it to be one an aggregation starts from
    /// (§6.10, "holds an integer column with a fractional value").
    /// Protects: nothing of a cut's validity; the rounds from starting at rows whose integer
    /// columns the search takes as integral (the number is the default of
    /// `Tolerances.integrality`; the specification's row gives none).
    static let mirMinFractionality = 1e-6

    /// `MIRCuts.boundDistance`: how far from both of its bounds, in absolute value, a
    /// continuous column must be at the point for the aggregation to cancel it with another
    /// row (§6.10, "strictly between its bounds").
    /// Protects: nothing of a cut's validity; the aggregation from spending one of its
    /// `mirMaxAggregation` rows on a column that the bound substitution takes care of: a
    /// column at a bound is the distance 0 from it and leaves the cut's violation as it is,
    /// and one that a solver left within its tolerance of a bound is such a column (an
    /// inference: the specification's row gives the number and not its reason). Absolute, in
    /// the column's own unit, as `mirVubTightness` is.
    static let mirBoundDistance = 1e-6

    /// `MIRCuts.maxAggregation`: the most rows an aggregation adds to the row it starts from
    /// (§6.10, "Aggregation").
    /// Protects: the time of a start row, which is one `mirCut` per row added and one for
    /// the start, each on a base as long as the rows used together; and the cuts from the
    /// length of such a base (an inference: §6.10 gives the number and not its reason).
    static let mirMaxAggregation = 4

    /// `MIRCuts.minViolation`: by how much, in absolute value on the structural columns, the
    /// point must violate a cut of an aggregation for the cut to be returned.
    /// Protects: the cut loop from cuts that the point violates by a rounding of the way
    /// back alone (in the substituted space the violation was above 0; the cut's own is that
    /// up to rounding); the least efficacy of `Cut.clean` is asked later and is relative to
    /// the cut's norm (an inference: the specification's row gives the number and not its
    /// reason).
    static let mirMinViolation = 1e-6

    // MARK: - Selection (§6.7)

    /// `CutPool.identityTolerance`: how far two coefficients or two right-hand sides may be
    /// apart, relative to the larger, in two cuts of a round that are stored as one.
    /// Protects: a round from counting one inequality twice, in two cuts that differ by
    /// rounding alone. (What keeps such a pair out of the LP is the parallelism filter of the
    /// selection; this does so where that filter is off.)
    static let cutIdentityTolerance = 1e-9

    // MARK: - The bound of a node and of a re-solve (§4.4, §6.3)

    /// `CutLoop.boundBox`, and the reach of the engines a search makes (`Simplex.makeNodeEngine`):
    /// where a column has no bound on one side, and for a node none that the rows imply, a dual
    /// bound reads one this many times as far from 0 as the point of the solve (or as 1, where
    /// the point is nearer).
    /// Protects: the search from a bound above the optimum. It is right while an optimal
    /// solution lies in that box (`L4` of `verification/lean/LoopBound.lean`; `N3` of
    /// `NodeReach.lean`). Of 4,831 re-solves of wide scale the engine's bound failed on 66 (10
    /// above a point of the LP, 56 missing); a factor of 10 leaves 7 above, 1,000 leaves 3 and
    /// 1,000,000 leaves 1. The price, on netlib: 1e-11 of the bound at 1,000, 1e-8 at 1,000,000.
    static let boundBox = 1_000.0

    // MARK: - The cut loop (§6.3)

    /// `CutLoop.resolveNodeBudgets`: the iterations one re-solve of the cut loop may take, in
    /// budgets of a node LP (max(1,000, 10·(m + n))).
    /// Protects: the search from a cut loop that spends without bound on one LP, while a round
    /// of up to a hundred rows gets more pivots than the one bound change of a node (the
    /// second half an inference: §6.3 gives the number and not its reason).
    static let resolveNodeBudgets = 4

    /// `CutLoop.propagationPasses`: the passes over the matrix that the propagation of the
    /// column bounds for the Gomory cuts may take (§6.5 step 2).
    /// Protects: the root from rows whose bounds creep. The number of §8.8 for a node and of
    /// `CoreConstants.impliedBoundPasses`; that it suits the root as well is an inference.
    static let cutPropagationPasses = 10

    /// `CutLoop.stallTolerance`: how little a round may move the bound, relative to
    /// max(1, |the bound after it|), to count as stalled (§6.3).
    /// Protects: the root from rounds that add rows to every later LP and gain nothing.
    static let cutStallTolerance = 1e-4

    /// `CutLoop.stalledRounds`: how many stalled rounds in a row end the loop (§6.3).
    /// Protects: the loop from ending on one round that only prepares the next (an inference:
    /// §6.3 gives the number and not its reason).
    static let cutStalledRounds = 3

    // MARK: - Clique cuts (§6.11)

    /// `CliqueCuts.literalFloor`: the value a literal has to exceed at the point of the
    /// relaxation to be taken by the clique separator, as a seed and as a member (§6.11).
    /// Protects: the separator from growing cliques out of literals that are 0 at the point
    /// and add nothing to a clique's sum there (an inference: §6.11 gives the number and not
    /// its reason).
    static let cliqueLiteralFloor = 0.05

    /// `CliqueCuts.minViolation`: a clique cut is kept when the point misses it by more than
    /// this (§6.11). Absolute: the cut's coefficients are ±1.
    /// Protects: the round from cuts that the point of the relaxation meets up to the
    /// engine's rounding, which would be rows that cut nothing off (an inference: §6.11 gives
    /// the number and not its reason).
    static let cliqueMinViolation = 1e-6

    // MARK: - Tableau rows

    /// `Tableau.smallestCertifiedProduct`: 2⁻⁹⁶⁸, the magnitude below which a product is not
    /// taken for exact on the word of its remainder.
    /// Protects: a row's error from a remainder that rounded to 0 and so proved nothing.
    static let smallestCertifiedProduct = 0x1p-968

    // MARK: - The joint pay of the free columns of a Gomory cut (§6.5 step 4)

    /// `GomoryCuts.Substitution.jointPayColumns`: the most columns without a bound that one combination of rows makes
    /// exact together: 16. The number is chosen, not derived: on the 4,000 problems of the review's generator (seed 2026)
    /// no cut needs more than 3.
    /// Protects: the separation from a dense system whose work grows with the square of its columns, for one row's cut.
    static let jointPayColumns = 16

    /// `GomoryCuts.Substitution.jointPayPivot`: 2⁻⁴⁰, the size below which a number is taken for the rounding of a 0 in the
    /// two eliminations of the joint pay: a pivot relative to the largest entry of its row, what a line has left to meet
    /// relative to the largest number that went into it.
    /// Protects: the two eliminations from a division by rounding. What comes of one would be refused by the tests behind
    /// them (`verification/lean/GomoryJointPay.lean`, `Tested`): this saves the work, no cut's validity rests on it.
    static let jointPayPivot = 0x1p-40

    // MARK: - Feasibility Jump (§8.3)

    /// `FeasibilityJump.samples`: how many columns with a positive score are drawn for one
    /// move; the best of them moves (§8.3).
    /// Protects: a step from a scan of every column with a positive score. The number of
    /// HiGHS (`maxMovesToEvaluate`); that a sample of this size is enough is an inference:
    /// §8.3 gives the number and not its reason.
    static let feasibilityJumpSamples = 25

    /// `FeasibilityJump.randomMoveProbability`: the probability that a move takes the first
    /// column drawn, whatever its score (§8.3).
    /// Protects: the search from taking the same best moves into the same local minimum time
    /// after time (an inference: §8.3 gives the number, the `randomVarProbability` of HiGHS,
    /// and not its reason).
    static let feasibilityJumpRandomMoveProbability = 0.001

    /// `FeasibilityJump.incrementGrowth`: what the increment of the weights is multiplied by
    /// at every local minimum (§8.3).
    /// Protects: the search from a local minimum it returns to: a row violated at a later
    /// minimum gains more weight than one violated at an earlier one, so the weights of old
    /// minima fade beside the new (an inference: §8.3 gives the number and not its reason).
    static let feasibilityJumpIncrementGrowth = 1.01

    /// `FeasibilityJump.weightLimit`: the weight above which every weight is rescaled (§8.3).
    /// Protects: the weights and the scores, sums of products of weights, from overflowing as
    /// the increment grows without end. The number of HiGHS.
    static let feasibilityJumpWeightLimit = 1e20

    /// `FeasibilityJump.weightRescale`: what every weight, the increment and the objective
    /// weight are multiplied by when a weight is above the limit (§8.3).
    /// Protects: the same sums: one factor for all keeps the order of the scores, and the
    /// reciprocal of the limit brings the largest weight back near 1. The number of HiGHS.
    static let feasibilityJumpWeightRescale = 1e-20

    /// `FeasibilityJump.stallDivisor`: a run ends once more than its budget divided by this
    /// has been spent without a lower violation at unit weights than the run has seen (§8.3:
    /// "a quarter of its budget").
    /// Protects: the budget of a search from a run that has stopped getting nearer a feasible
    /// point; what is left goes to a restart from the run's best point.
    static let feasibilityJumpStallDivisor = 4

    /// `FeasibilityJump.baseWork`: the work a search of effort 1 may do whatever the size of
    /// the problem (§8.3: "effort × (1,000,000 + 200·nnz)").
    /// Protects: a small problem from a search that ends before it has left its start, and
    /// the solve from a heuristic without an end. The number of §8.3, after Spoorendonk
    /// (2026); that it suits is an inference.
    static let feasibilityJumpBaseWork = 1_000_000

    /// `FeasibilityJump.workPerNonzero`: the work a search of effort 1 may do more for every
    /// stored entry of the matrix (§8.3).
    /// Protects: a large problem from a search too short to visit its entries more than a
    /// few times; the budget stays proportional to the size, so the heuristic's share of a
    /// solve does not grow with it. The number of §8.3; that it suits is an inference.
    static let feasibilityJumpWorkPerNonzero = 200

    /// `FeasibilityJump.minimumImprovement`: a candidate is kept when its objective is lower
    /// than the best kept by more than this, relative to the larger of 1 and its magnitude.
    /// Protects: the list of candidates from one entry for every local minimum of a search
    /// that improves by a hair, each a copy of the point. The number of HiGHS
    /// (`kMinRelativeObjectiveImprovement`).
    static let feasibilityJumpMinimumImprovement = 1e-4

    /// `FeasibilityJump.checkInterval`: the work after which a run makes its gate look at the
    /// clock and the stop flag whatever the gate's own count (§3.2, liveness).
    /// Protects: the stop of a run whose steps differ in cost by orders of magnitude. The
    /// gate counts calls, not work: after a stretch of cheap steps it reads the clock only
    /// every 64th call, and 64 costly steps then pass before a deadline is seen. HiGHS
    /// spaces its own check by work in the same way (`CALLBACK_EFFORT`, `feasibilityjump.hh`,
    /// line 787), every 500,000. That number is not taken: 500,000 work is about 20 ms in an
    /// optimized build and about 2 s in an unoptimized one (a step of 250,515 work on a model
    /// of 200,257 nonzeros was measured at 10.4 ms and at about 1 s), above the 0.8 s the
    /// liveness tests give a stop there. 10,000 work is under half a millisecond optimized,
    /// within the gate's own aim of a look about every millisecond, and about 40 ms
    /// unoptimized. That it suits another machine is an inference.
    static let feasibilityJumpCheckInterval = 10_000

    /// `BranchAndBound.solve`: where the presolve has decided every integer column, the point of the LP that is left may miss
    /// a row with integer columns by this many times what a value 1e-6 off is worth there, and is no answer where it
    /// misses the row by more (`IncumbentRule.openRows`).
    /// Protects: the answer from a point whole units beyond a side of 10¹², which the final check takes within 1e-6 of the
    /// side; and a point near its rows from being lost, as the check lets a row be missed by this much at sides up to 10.
    static let presolvedPointErrors = 10.0

    // MARK: - The search for a point behind an unbounded root LP (specification v0.2 §9.5)

    /// `BranchAndBound.searchForAPoint`: how many nodes its first run, the one with every cost set to zero, has for each
    /// integer column that can be split, on a model with one that its splits need not come to the end of
    /// (`CompiledLP.openIntegerColumns`). A dive to a point takes about one for each.
    /// Protects: a caller without a limit from a search that goes outward for ever. On 2x − 2y + s = 1, s in 0...½,
    /// every branch leaves a box that is as large as the one before, and there is no point: 4,155,092 nodes in
    /// 120 s (review of group UNB-01), and no answer.
    /// Measured on the review's families, the 850 models whose root LP is unbounded: 762 have a point. With 20 for each
    /// column this run finds one in 729 of them on one worker and in 744 on eight, with 5,000 whatever the model in 740
    /// and 761. What it leaves, the second run finds in 421 more at the most, so more nodes here only come before an
    /// answer: the longest of the 762 searches takes 541 nodes, and with 1,000 for the first run it took 1,421.
    static let pointSearchNodesPerColumn = 20

    /// The same: how many its second run, the one that looks for a point near zero, has for each open column.
    /// Protects: as above, and the answers from being fewer than they were before the search had a limit.
    /// Measured on the same models: it finds a point in every one that has one, after 70 nodes for each open column at most,
    /// and proves that there is none in each of the 25 where a run with costs of zero does so within 5,000 nodes, after 464 at
    /// most (2,319 for five columns; with costs of zero that model takes 2,972, and the default presolve decides
    /// it by `.integerRows`, which this measure had off). Of the other 63, none of which has a point by HiGHS, neither
    /// run decides one in 5,000.
    static let nearestPointNodesPerColumn = 500

    /// The same: the most nodes of any of its runs that has a limit of its own, and what the run with zero costs has when
    /// it is made again after the second run, on a model where some integer columns have an end and some have none.
    /// Protects: the answers of models whose tree is long and ends by the columns that have an end, or whose point is
    /// hard to find for reasons that have nothing to do with a missing bound; and, as the limits above, a caller
    /// without a limit from a search that an open column takes outward for ever. The number is chosen, not derived.
    /// Where every integer column has an end, no run has a limit of its own (`CompiledLP.firstRunNodesOfAPointSearch`):
    /// that tree ends, however long it is, and it is the caller's limits that say how long to wait for it, as they do
    /// for any other search.
    static let pointSearchBoxedNodes = 100_000

    /// `CompiledLP.openIntegerColumns`: how far apart the bounds of an integer column are at least, for the search for a
    /// point to take it for one without an end.
    /// Protects: a model from the far larger limit above, where a bound of a million is as good as none. The number is
    /// chosen, not derived: a hundredth of that limit. An integer column of the review's families lacks a bound or has two
    /// that are 7 apart at the most, so nothing measured there depends on it.
    static let pointSearchOpenRange = 1_000.0

    /// `IntegerRow.partsOfTheLeast`: down to which part of a row's least coefficient a common step is looked for, where
    /// no power of ten makes the coefficients whole.
    /// Protects: a proof from a point that nobody can read (`IncumbentRule.canBeRead`) in a row of thirds or
    /// sevenths, whose step a power of ten does not find; and from finding "steps" in coefficients that have none. The
    /// number is chosen, not derived.
    static let pointRowParts = 100
}
