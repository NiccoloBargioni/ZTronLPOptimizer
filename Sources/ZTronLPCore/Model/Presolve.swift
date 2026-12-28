// Presolve (specification v0.1 §5.3, v0.2 §7).
//
// Each rule has a postsolve that restores primal and dual values and the basis. Rules run to
// a fixed point (at most `Options.maxPasses` passes). The rules of v0.1:
//
//   1. Fixed columns (xl == xu): substitute, move to c₀, remove.
//   2. Singleton rows: become a bound on the variable; the row's dual is reconstructed from
//      the reduced cost in postsolve.
//   3. Empty rows: check `rl ≤ 0 ≤ ru`, remove. A side may miss 0 by what rounding can
//      explain (the feasibility tolerance or the rounding floor of what was moved into the
//      bound, plus the rounding accounted for it), never by more than the relative tolerance
//      it had before (v0.2 §4.3 as revised 2026-12-12; `PresolveWorkspace.emptyRowTolerance`).
//   4. Empty columns: fix at the bound that improves the objective.
//   5. Singleton constraints from the DSL are lowered to bounds by `compile()` itself.
//   6. Bound tightening on integer columns: round fractional bounds inward. A bound within
//      the feasibility tolerance of an integer is that integer, and so is one within 1e-9
//      relative and the integrality tolerance (`PresolveWorkspace.integerSnap`).
//
// The rules of v0.2 §7.2, each in a file `PresolveRules+<Name>.swift` with its reduction; a
// rule is in the default set `Options.Rules.all` once its group is finished:
//
//   P1. Activity bounds (`PresolveRules+Activity.swift`): not a reduction. The minimum and
//       maximum activity of every row, and the test that ends a run as infeasible when a row
//       cannot hold; it runs when a rule beyond v0.1 is requested.
//   P2. Redundant rows (`PresolveRules+RedundantRows.swift`): a row that cannot bind is
//       removed (dual 0, logical basic); a side that alone cannot bind becomes infinite.
//
//   P3. Forcing rows (`PresolveRules+ForcingRows.swift`): a row whose activity bound meets
//       its bound is removed with its columns, each fixed at the bound that attains it
//       (nonbasic there, never "fixed"). The row's dual is the value nearest to 0 that
//       leaves the reduced cost of each of those columns on the side of its bound; its
//       logical is basic until PRE-08.3.
//
//   P4. Dominated columns (`PresolveRules+DominatedColumns.swift`): a column that neither
//       its cost nor a row keeps off a bound is fixed there and removed (nonbasic at that
//       bound; nothing for the duals). One that improves forever is recorded and kept.
//
//   P5. Slack column singletons (`PresolveRules+SlackColumns.swift`): a continuous column
//       without cost that is in one row is removed and the row widened by the column's
//       range (the value from the row in postsolve; the row's dual unchanged). A row the
//       widening leaves without bounds is P2's on the next pass (dual 0).
//
//   P6. Free column singletons (`PresolveRules+FreeColumnSingletons.swift`): a continuous
//       column without bounds that is in one row, an equation, is removed with that row;
//       its cost moves onto the other columns of the row and into the objective constant
//       (the value from the row in postsolve, basic; the row's dual c_j / a_ij, its logical
//       nonbasic and fixed).
//
//   P7. Duplicate rows (`PresolveRules+DuplicateRows.swift`): a row that is a multiple of
//       an earlier one is merged into it (the tighter end on each side) and removed. Not
//       in `Options.Rules.all` yet: it runs where `Options.rules` names it. The merged
//       row's dual goes to the row that supplied the end it leans on, over the ratio for
//       the removed row (PRE-14.3); in a basis the logical of the row that supplied the
//       end the merged row is nonbasic at is the nonbasic one and the other row's is
//       basic (PRE-14.4).
//
//   P8. Duplicate columns (`PresolveRules+DuplicateColumns.swift`): of two continuous
//       columns that are multiples of one another, with costs in the same ratio the
//       multiple is merged into the earlier column, which becomes `z = x_j + λ·x_k` with the
//       range of z (the value split again in postsolve, the statuses by the split; nothing
//       for the duals); with other costs the one that is not the cheaper is fixed at a
//       bound where the cheaper has no bound in its way (P4's step and postsolve).
//
// Bound tightening by activity, integer rows, coefficient tightening and doubleton equations
// have their members in `Options.Rules` and no rule behind them yet.
//
// The rules, their pass loop and the assembly of the reduced problem are methods of
// `PresolveWorkspace`; `Presolve.run` drives them, and the postsolve is in this file.

/// The result of presolving a problem, and the means to map a solution of the reduced problem
/// back to the original one.
public struct Presolve: Sendable {
    /// What the presolve concluded.
    public enum Outcome: Sendable, Hashable {
        /// Solve `reduced`, then postsolve.
        case reduced
        /// Every row and column was removed; `expandPrimal([])` is an optimal solution. Not for certain
        /// where the package's `forcedFloor` is set: forcing rows gave up a slack that is worth more
        /// than rounding there, and the engines solve the problem as given again.
        case solved
        /// The model has no feasible point; the string says why.
        case infeasible(String)
    }

    /// How much the presolve is allowed to do.
    public enum Mode: Sendable, Hashable {
        /// Nothing: the reduced problem is the original one.
        case off
        /// Tighten bounds (singleton rows and integer rounding, rules 2 and 6) but keep every
        /// row and column, so indices are unchanged. Branch and bound uses this: its node
        /// LPs, bases and bound changes all live in the original column space. The activity
        /// test of P1 runs here too when `Options.rules` goes beyond v0.1, and bound
        /// tightening by activity (rule M1, `Rules.boundTightening`) when `Options.rules`
        /// names it, which the default rules do since PRE-21.6: a rule of this mode alone,
        /// which records no step. So branch and bound's root presolve, a default run in
        /// this mode, tightens bounds by M1. The rules P2, P3 and P4 run here as bound
        /// changes when `Options.rules` names them, which the default rules do (M2 of §7.3,
        /// since PRE-22.5): a redundant row is freed (its sides that cannot bind become
        /// infinite), the columns of a forcing row and a dominated column are fixed through
        /// their bounds; every row and column stays and no step is recorded. A dominated
        /// column fixed so keeps the optimum, not every feasible point. The other rules
        /// that remove rows or columns (fixed columns, empty rows and columns, slack
        /// columns, free column singletons, duplicate rows and columns) do nothing.
        case boundsOnly
        /// Every rule of `Options.rules`: rows and columns may be removed.
        case full
        /// Every rule of `Options.rules`, on a problem with integer columns (specification
        /// v0.2 §7.7): rows and columns may be removed as in `.full`, and what the run owes
        /// is a **primal** postsolve only (`expandPrimal`). A run in this mode removes rows
        /// and columns by the same forms of the rules as a run in mode `.full`, and records
        /// the same steps; and rule M1 (bound tightening by activity) is in its pass, after
        /// P1, on every problem, which it is not in mode `.full` (MPR-01.3): under rules
        /// that hold `.boundTightening` the two modes are not the same run, on a linear
        /// program either. The rule set meant for it is `Options.Rules.milp`. Since group
        /// MPR-01. A new case of a public enumeration: a client that switches over `Mode`
        /// exhaustively has to name it.
        case reduceMILP
    }

    /// Options of a presolve run (specification v0.2 §7.1).
    public struct Options: Sendable, Equatable {
        /// The rules that may fire.
        ///
        /// What is not a rule and always runs, whatever the set:
        ///
        /// - the consistency check of each column's bounds that ends a run (a lower bound above
        ///   the upper bound is infeasible), with the substitution of bounds that cross by
        ///   no more than the feasibility tolerance, an absolute number
        ///   (`CompiledLP.boundsCross`), into a fixed column (for an integer column only when
        ///   `.integerRounding` is off: with it on, the rounding absorbs the noise);
        /// - where rows may be removed (modes `.full` and `.reduceMILP`), the check of each active row that has no
        ///   active column left: if its bounds, shifted by the substituted columns, exclude 0 the
        ///   run is infeasible. It removes nothing and records nothing.
        ///
        /// What is not a rule and runs only when the set holds a member outside `v01`: the
        /// activity test of P1 (v0.2 §7.2), which ends the run as infeasible when a row with at
        /// least two columns left cannot hold over the bounds. With a subset of `v01` an
        /// infeasible problem is handed on as a reduced one, as in v0.1.
        ///
        /// With `.emptyRows` off and every column removed the result can be a reduced problem
        /// with rows and no columns. The set does not choose between keeping and removing rows
        /// and columns: that is `Mode`.
        public struct Rules: OptionSet, Sendable, Hashable {
            /// One bit per member.
            public let rawValue: UInt32
            /// The set with the given bits.
            public init(rawValue: UInt32) { self.rawValue = rawValue }

            /// Rule 1: columns with equal bounds are substituted out.
            public static let fixedColumns = Rules(rawValue: 1 << 0)
            /// Rule 2: a row with one column becomes a bound.
            public static let singletonRows = Rules(rawValue: 1 << 1)
            /// Rule 3: a row without columns is checked and removed.
            public static let emptyRows = Rules(rawValue: 1 << 2)
            /// Rule 4: a column without rows goes to its best bound.
            public static let emptyColumns = Rules(rawValue: 1 << 3)
            /// Rule 6: bounds of integer columns are rounded inward.
            public static let integerRounding = Rules(rawValue: 1 << 4)
            /// Rule P2 (v0.2 §7.2): a row with two or more columns that no point in the bounds
            /// can violate is removed; one side of it that alone cannot bind becomes infinite.
            /// That is mode `.full`. In mode `.boundsOnly` the row stays and each side that
            /// cannot bind becomes infinite (M2 of §7.3, since PRE-22.5); no step is recorded.
            public static let redundantRows = Rules(rawValue: 1 << 5)
            /// Rule P3 (v0.2 §7.2): a row with two or more columns whose activity bound meets
            /// its bound is removed, with every column of it fixed at the bound that attains
            /// the activity bound. That is mode `.full`. In mode `.boundsOnly` the columns are
            /// fixed through their bounds (`xl = xu`) and the row and the columns stay (M2 of
            /// §7.3, since PRE-22.5); no step is recorded.
            public static let forcingRows = Rules(rawValue: 1 << 6)
            /// Rule P4 (v0.2 §7.2): a column whose cost does not ask it to leave a bound and
            /// that no row keeps there is fixed at that bound and removed (c_j ≥ 0, no row
            /// that lowering it can violate, a finite lower bound; or the mirror at the
            /// upper bound). With a cost and no such bound the column improves forever: it
            /// is recorded (`unboundedColumn`) and kept. That is mode `.full`. In mode
            /// `.boundsOnly` the column is fixed through its bounds (`xl = xu`) and stays (M2
            /// of §7.3, since PRE-22.5), an integer column only at a whole bound; no step is
            /// recorded, and a column that improves forever is recorded there too.
            public static let dominatedColumns = Rules(rawValue: 1 << 7)
            /// Rule P5 (v0.2 §7.2): a continuous column with no cost that is in one row (a
            /// slack) is removed, and the row is widened by the column's range: for an
            /// entry a > 0, `rl ← rl − a·xu`, `ru ← ru − a·xl`; reversed for a < 0; an
            /// infinite bound of the column makes that side of the row infinite. Mode
            /// `.full` only.
            public static let slackColumns = Rules(rawValue: 1 << 8)
            /// Rule P6 (v0.2 §7.2): a continuous column without bounds that is in one row,
            /// an equation, is removed together with that row, which defines it: with the
            /// entry a, the cost c_j and the row bound b, the costs of the other columns
            /// of the row become `c_k − c_j·a_ik / a` and the objective constant grows by
            /// `c_j·b / a`. A cost that comes out within the rounding of its own update is
            /// written as 0 (`Options.zeroCost`). Mode `.full` only.
            public static let freeColumnSingletons = Rules(rawValue: 1 << 9)
            /// Rule P7 (v0.2 §7.2): a row that is a multiple of an earlier row (to the merge
            /// test of `PresolveRules+DuplicateRows.swift`) is merged into it: the earlier
            /// row takes the tighter end on each side and the multiple is removed; ranges
            /// that do not meet end the run as infeasible. Mode `.full` only. Among the
            /// default rules (`all`) since PRE-14.6.
            public static let duplicateRows = Rules(rawValue: 1 << 10)
            /// Rule P8 (v0.2 §7.2): of two continuous columns that are multiples of one
            /// another (to the tests of `PresolveRules+DuplicateColumns.swift`), with costs
            /// in the columns' ratio the multiple is merged into the earlier column, which
            /// takes the range of `x_j + λ·x_k`, and is removed; with other costs the one
            /// that is not the cheaper is fixed at a bound and removed where the cheaper
            /// has no bound in its way. `nearDuplicateColumns` says which pairs are taken.
            /// Mode `.full` only.
            public static let duplicateColumns = Rules(rawValue: 1 << 11)
            /// Rule M1 (v0.2 §7.3): bound tightening by activity. From a row and one of
            /// its columns, the bounds the row implies on the column over the bounds of
            /// its other columns replace the column's own: an integer column's rounded
            /// inward, and a bound only where it improves by more than 1e-3·max(1, range)
            /// or becomes finite. Bounds that cross beyond the feasibility tolerance end
            /// the run as infeasible. Modes `.boundsOnly` and `.reduceMILP` (since
            /// MPR-01.3): in mode `.full` the rule does nothing. Among the default rules (`all`) since PRE-21.6: the default
            /// presolve of an LP (mode `.full`) does what it did, and branch and bound's
            /// root presolve (mode `.boundsOnly`) tightens bounds by it.
            public static let boundTightening = Rules(rawValue: 1 << 12)
            /// Rule M3 (v0.2 §7.3, group PRE-23): integer rows. A row whose columns are all
            /// integer and whose coefficients are whole multiples of one number g (found
            /// through a power of ten up to 10⁶ and their greatest common divisor) has its
            /// bounds rounded inward to multiples of g, an end only where that is tighter;
            /// a row without a multiple of g between its bounds ends the run as
            /// infeasible. Modes `.boundsOnly` and `.reduceMILP`: in mode `.full` the rule
            /// does nothing. No step in any mode. Among the default rules (`all`) since
            /// PRE-23.5.
            public static let integerRows = Rules(rawValue: 1 << 13)
            /// Coefficient tightening (reserved).
            public static let coefficientTightening = Rules(rawValue: 1 << 14)
            /// Doubleton equations (v0.2 §7.8, groups MPR-03 and MPR-04): an equality row
            /// with two columns left removes one of them by substitution. In the modes
            /// that remove rows and columns: `.reduceMILP` since MPR-03.6, `.full` since
            /// MPR-04.4, with the postsolve of the point, the duals and the basis. Nothing
            /// in mode `.boundsOnly`.
            public static let doubletonEquations = Rules(rawValue: 1 << 15)
            /// Probing on binary columns (v0.2 §7.9, group PRB-01): after the pass loop each
            /// binary column of the working problem is fixed at 1 and at 0 on a propagator,
            /// and what the two propagations show is concluded (a column fixed, bounds of
            /// other columns tightened, the problem infeasible). Mode `.reduceMILP` only:
            /// in modes `.boundsOnly` and `.full` the bit does nothing. A member of neither
            /// `all` nor `milp`: a run names it explicitly. The seventeenth bit, the first
            /// beyond the sixteen of v0.1 and §7.2 to §7.8.
            public static let probing = Rules(rawValue: 1 << 16)

            /// The five rules of v0.1.
            public static let v01: Rules = [.fixedColumns, .singletonRows, .emptyRows, .emptyColumns, .integerRounding]
            /// The rules of the default presolve: those of v0.1, redundant rows (P2),
            /// forcing rows (P3), dominated columns (P4), slack columns (P5), free
            /// column singletons (P6), duplicate rows (P7, since PRE-14.6), duplicate
            /// columns (P8, since PRE-16.6) and bound tightening by activity (M1, §7.3,
            /// since PRE-21.6). A rule joins this set in the last step of its group, once
            /// its postsolve is complete; M1 has none to complete, since it records no
            /// step in any mode. It runs in modes `.boundsOnly` and `.reduceMILP` (since
            /// MPR-01.3) and stays out of mode `.full`: the default presolve of an LP
            /// (mode `.full`) does what it did before M1 joined, and branch and bound's
            /// root presolve (mode `.boundsOnly`) tightens bounds by M1. In mode
            /// `.reduceMILP` rows and columns are removed around it, and the duals and
            /// the basis of the reduced problem are then not those of the model
            /// (`hasDualPostsolve`). Since
            /// PRE-22.5 that root presolve also runs P2, P3 and P4 as bound changes (M2 of
            /// §7.3): they are members of this set already, and in mode `.boundsOnly`
            /// they free a redundant row and fix through the bounds. Since
            /// the set holds a member outside `v01`, the activity test of P1 runs by
            /// default. Since PRE-23.5 integer rows (M3, §7.3) are a member: like M1 the
            /// rule records no step, runs in modes `.boundsOnly` and `.reduceMILP` and
            /// stays out of mode `.full`, and it fires only on a row whose columns are all
            /// integer, so the default presolve of an LP does what it did.
            public static let all: Rules = v01.union([
                .redundantRows, .forcingRows, .dominatedColumns, .slackColumns, .freeColumnSingletons,
                .duplicateRows, .duplicateColumns, .boundTightening, .integerRows,
            ])
            /// The rules of mode `.reduceMILP` (v0.2 §7.7): those of `all`, and doubleton
            /// equations (§7.8; in the pass since MPR-03.6, with a primal postsolve, and
            /// with the postsolve of the duals and the basis since MPR-04.3). Since
            /// MPR-04.4 a run of mode `.full` under this set takes doubleton equations
            /// too; in mode `.boundsOnly` it does what a run under `all` does.
            public static let milp: Rules = all.union(.doubletonEquations)
        }

        /// The rules that may fire; `.all` by default.
        public var rules: Rules
        /// At most this many passes over the problem (liveness, v0.1 §12.2); 20 by default.
        /// 0 runs no pass; a negative value is read as 0. The final checks and the bound
        /// normalization (integer rounding, if its rule is on) run after the last pass in any
        /// case.
        public var maxPasses: Int

        /// When a cost that rule P6 (free column singletons) computed for another column of the
        /// removed equation is written as 0 (v0.2 §7.2, P6 as revised; §13.17 item 28).
        ///
        /// The rule computes `q = fl(c_j / a_ij)` once and each cost as `fl(c_k − q·a_ik)`. A
        /// cost that is 0 in exact arithmetic comes out as the rounding of `q` times the
        /// entry, of either sign, and the rules that read the sign of a cost would read that
        /// rounding as a cost. Both cases write `+0.0` for a cost within a threshold; they
        /// differ in the threshold. The choice is open (§13.17 item 28) and is kept as this
        /// switch.
        public enum ZeroCost: Sendable, Equatable, CaseIterable {
            /// The default. The threshold is the accounted rounding of the update,
            /// `2⁻⁵³·|q·a_ik|` rounded once. Every cost that is 0 in exact arithmetic is
            /// written as 0, and a cost that is kept has the sign of the exact cost
            /// (`FreeColumnSingletonCost.lean`: `exact_zero_is_caught`,
            /// `kept_cost_has_the_exact_sign`). A cost written as 0 is within
            /// `((1 + 2⁻⁵³)² + 1)·2⁻⁵³·|q·a_ik|` of the exact one (`written_zero_is_near_zero`).
            /// What it leaves: a cost whose own data were rounded (a compensation the modeller
            /// computed in another order) is off its product by more than this and is kept. In
            /// either case no column is recorded as improving forever for a cost that such
            /// roundings account for (`PresolveWorkspace.dropRoundedCost(column:)`).
            case withinAccountedRounding
            /// The threshold of `.withinAccountedRounding` plus `CompiledLP.roundingFloorUnits`
            /// units in the last place of the larger of `|c_k|` and `|q·a_ik|`. It also writes
            /// 0 for a cost whose data are a few units in the last place off the product
            /// (`floor_is_never_stricter`, `floor_written_zero_is_near_zero`,
            /// `floor_catches_rounded_data`). What it costs: such a cost may be a real one, so
            /// a kept cost no longer has the sign of the exact cost for certain, and a
            /// problem that falls by a cost of that size along a column without a bound is
            /// answered as having an optimum.
            case withinRoundingFloor
        }

        /// When rule P6 writes a computed cost as 0; `.withinAccountedRounding` by default.
        /// Read by rule P6 only.
        public var zeroCost: ZeroCost

        /// Which pairs of duplicate columns rule P8 acts on (v0.2 §7.2, P8; §13.17 item 35).
        ///
        /// The detection returns a pair when one column is a multiple of the other to 1e-10,
        /// entry by entry. With the residual `r_i = a_ik − λ·a_ij` of every row, a pair is a
        /// **rounded multiple** when every `|r_i| ≤ 4·2⁻⁵³·|a_ik|` (what the rounding of the
        /// multiple can leave) and a **near multiple** otherwise. The three cases differ in
        /// what the rule does with a near multiple. The choice was left open as this switch
        /// (§13.17 item 35), to be decided by measurement. Since 2026-12-25 the default is
        /// `.left` (§13.17 item 106): the two high findings of the closing review of group
        /// PRE-15 are in what `.acceptedInsideRange` does with a near multiple, and each case
        /// below says what was measured of it. The real models of the sweep have not been
        /// asked yet.
        ///
        /// One knob for both halves of the rule. For the domination (PRE-15.4) it reads
        /// the columns of a pair it fixes a column of. For the merge (PRE-16.2) it reads
        /// the columns and the costs of the pair it merges: the columns as above, with the
        /// larger magnitude of the removed column's bounds in the place of the range (a row
        /// of the merged problem is off by `r_i·x_k`); the costs, which the classification
        /// calls proportional to 1e-10, as a **rounded product**
        /// (`|c_k − fl(λ·c_j)| ≤ 4·2⁻⁵³·max(|c_k|, |fl(λ·c_j)|)`) or a near one. Each case
        /// below says what it does with a near multiple; with near costs it does the same,
        /// "inside the range" being `|c_k − fl(λ·c_j)| ≤ dualFeasibility·min(1, |λ|)`.
        public enum NearDuplicateColumns: Sendable, Equatable, CaseIterable {
            /// Every pair of the detection is taken, and no residual is computed: the rule
            /// as the specification first had it. What it costs: a near multiple with a wide
            /// range moves its rows by more than the feasibility tolerance, and a feasible
            /// problem is answered infeasible (columns (1, 1) and (1, 1 + 9e-11), a range of
            /// 1e6: the rows end 5e-5 apart).
            case accepted
            /// The rule as built, and the default until 2026-12-25. A rounded multiple is
            /// taken whatever the bounds; a near multiple only where the range `w` of the
            /// column that is fixed is finite and every row has `|r_i|·w` (over `|λ|` when
            /// the fixed column is the kept one) within its removal tolerance. What it
            /// costs: each pair is judged on its own, so several near multiples fixed into
            /// one column can move a row past its tolerance together, and the reduced cost
            /// of a column fixed or merged this way is off by the duals times the
            /// residuals, which nothing bounds (`ReviewPRE15GroupFindingTests`,
            /// `RepairPRE15FindingTests`). Measured (§13.17 item 106;
            /// `DefaultLeavesNearMultiplesTests`): on 400 seeded problems with 2 to 12 near
            /// multiples of one column, each written from a point of its own, the rule
            /// fires 1,786 times on 378 behind this reading, and the dual simplex then
            /// answers otherwise than without presolve on 224 (another word, or an
            /// objective more than a millionth away; on 151 two optima more than a
            /// hundredth apart) and calls 19 objectives optimal that are above the
            /// objective of that point by 0.16 % to 74 % of it (with the near multiples
            /// left, as without presolve, none is above it by more than 4.1e-6 of it,
            /// which is what the rounding of the rows is worth at the duals of these
            /// problems); on the review's problem of three near multiples the presolve
            /// answers infeasible where there is a point.
            case acceptedInsideRange
            /// The default since 2026-12-25 (§13.17 item 106). Only a rounded multiple is
            /// taken; a near multiple is left to the engine, both columns staying, and of
            /// the costs only a rounded product. What it costs, measured (item 106): the
            /// reductions that `.acceptedInsideRange` makes through the range test and
            /// through the dual feasibility tolerance are not made. On 1,000 planted
            /// problems whose copies of columns are moved by up to 4.5e-11 on two seeds of
            /// three the rule fires 2,842 times where that reading fires 6,470; on 1,995
            /// wide planted problems, whose copies are exact, 8,036 times against 8,258
            /// (41,436 columns leave against 41,671). Of the 219 merges that are not made
            /// there, 208 are refused by the test of the costs alone: the working costs,
            /// which earlier steps of the run have moved, are no longer a rounded product;
            /// 58 of them are of columns that are multiples as written, 150 of columns that
            /// became multiples when rows left. Those are healthy pairs, and a reduction is
            /// what is lost: no planted optimum is lost on either family. On the 400 seeded
            /// problems above the engine gets the nearly parallel columns: the dual simplex
            /// ends 75 of them in a numerical failure, as without presolve, where it ends
            /// 53 behind `.acceptedInsideRange`
            /// (`DefaultLeavesNearMultiplesTests.whatTheDefaultDoesNotMergeOnTheWidePlantedProblems`
            /// and the test of the family beside it).
            case left
        }

        /// What rule P8 does with a pair of duplicate columns that is a multiple only to the
        /// detection's tolerance; `.left` by default (`.acceptedInsideRange` until
        /// 2026-12-25, §13.17 item 106). Read by rule P8 only.
        public var nearDuplicateColumns: NearDuplicateColumns

        /// In whose units rule M1 (bound tightening by activity, v0.2 §7.3) reads the
        /// feasibility tolerance (§13.17 item 42; the owner, 2026-12-20: "Build the switch").
        /// Two readings of one rule, to be decided by measurement: neither is the exact one,
        /// which has no tolerance.
        public enum BoundTighteningTolerance: Sendable, Equatable, CaseIterable {
            /// In the column's units, the reading of HiGHS and the default: the bound a row
            /// implies is the exact quotient, an integer column's is rounded inward with a
            /// snap of the feasibility tolerance (`boundTighteningSnap`), and a column whose
            /// bounds then cross by more than the tolerance ends the run as infeasible, where
            /// that stands without the rounding of the ends (`Presolve.verdict`).
            /// What it costs: a point that misses a row by less than the search admits on a
            /// row can lie outside the bound, behind a coefficient below 1 in magnitude or
            /// at a large magnitude, and the search with M1 then answers otherwise than
            /// the search without it (`BoundTighteningSmallCoefficientFindingTests`,
            /// `BoundTighteningLargeMagnitudeFindingTests`; HiGHS answers such a model
            /// otherwise with its presolve than without).
            case column
            /// In the row's units, as the search's incumbent rule reads it (§9.5): a bound
            /// is taken only where no point that rule admits lies outside it. The bounds
            /// are those of `LinearPropagator` (§8.2), run over the problem's rows from the
            /// run's working bounds: each row with its allowance, the feasibility tolerance
            /// in the row's unit plus the rounding the rule allows on the row's sum. What
            /// it costs: weaker bounds (at a large magnitude the rounding term is the
            /// larger one and a row may give nothing), and a propagation over the whole
            /// problem in each pass.
            case row
        }

        /// How rule M1 reads the tolerance; `.column` by default. Read by M1 in mode
        /// `.boundsOnly` only: in mode `.reduceMILP`, where M1 runs as well (MPR-01.3), the
        /// reading is `.column` whatever this says, because the reading `.row` feeds a
        /// propagator over the problem as given, which is wrong once P8 has merged two
        /// columns.
        public var boundTighteningTolerance: BoundTighteningTolerance

        /// A fault for the postsolve to commit (specification v0.2 §13.1, step DEF-01.5);
        /// `nil`, no fault, unless a test sets it. `Presolve.run` runs as without it and
        /// hands it to its result, if that has a postsolve (`Presolve.postsolveFault`).
        package var postsolveFault: PostsolveFault? = nil
        /// Whether a run in mode `.full` keeps a snapshot of its working state per step
        /// (specification v0.2 §13.1, step DEF-01.7; `Presolve.snapshots`); `false` unless
        /// the solve runs under the `.presolve` audit (`auditing(_:)`). The run itself is
        /// the same with it and without.
        package var keepsSnapshots = false

        /// Options with every rule, at most 20 passes and the default reading of a computed
        /// cost, of a near multiple among duplicate columns and of M1's tolerance unless
        /// told otherwise.
        public init(
            rules: Rules = .all, maxPasses: Int = 20, zeroCost: ZeroCost = .withinAccountedRounding,
            nearDuplicateColumns: NearDuplicateColumns = .left,
            boundTighteningTolerance: BoundTighteningTolerance = .column
        ) {
            self.rules = rules
            self.maxPasses = maxPasses
            self.zeroCost = zeroCost
            self.nearDuplicateColumns = nearDuplicateColumns
            self.boundTighteningTolerance = boundTighteningTolerance
        }
    }

    /// What a presolve run did: how often each rule fired and what it removed or tightened.
    public struct Statistics: Sendable, Equatable {
        /// Per rule, indexed by the position of its bit in `Options.Rules`. Sixteen entries,
        /// one for each of the first sixteen members; a later member (`.probing`, bit 16)
        /// gets its entry at its first firing, so the statistics of a run in which no such
        /// member fired are, stored and printed, what they were before there was one.
        private var counts = [Int](repeating: 0, count: 16)
        /// Rows removed from the problem.
        public internal(set) var rowsRemoved = 0
        /// Columns removed from the problem.
        public internal(set) var columnsRemoved = 0
        /// Column bounds that were tightened: by a singleton row, by integer rounding, by
        /// bound tightening by activity (rule M1, modes `.boundsOnly` and `.reduceMILP`), and by a forcing
        /// row and a dominated column that fix through the bounds (rules P3 and P4 in mode
        /// `.boundsOnly`, M2 of §7.3: one for each bound replaced; in mode `.full` the same
        /// rules remove the columns and count them in `columnsRemoved`). Counted in mode
        /// `.boundsOnly` too, where no step is recorded.
        public internal(set) var boundsTightened = 0
        /// Row ends that a kept row took from the duplicate row merged into it (rule P7): the
        /// ends of the intersection that come from the removed row. Read from the step
        /// `.duplicateRow` (its flags `lowerFromRemoved`, `upperFromRemoved`: one per flag set),
        /// so mode `.full` only. Not in `boundsTightened`, which is the columns' (PRE-17.4).
        /// The merge of rule P8 is counted in neither: the kept column takes the range of
        /// `z = x_j + λ·x_k`, another variable's range and not a tighter one of its own.
        public internal(set) var rowBoundsTightened = 0

        /// No rule has fired.
        public init() {}

        /// How many times `rule` fired. For a set of several rules, the sum over its members.
        public func fired(_ rule: Options.Rules) -> Int {
            var total = 0
            for k in counts.indices where rule.rawValue & (1 << UInt32(k)) != 0 { total += counts[k] }
            return total
        }

        /// Counts one firing of the single rule `rule`, adds `boundsTightened` (column bounds,
        /// as the caller counted them), and counts what `step`, if there is one, removed. A
        /// `.duplicateRow` step also adds to `rowBoundsTightened` one for each end its flags
        /// say the kept row took from the removed row (rule P7 passes no count: the step says
        /// it). A `.mergedColumn` step counts its column and no bound: the kept column's new
        /// bounds are the range of the merged variable, not a tightening.
        /// `PresolveWorkspace.record` is the only caller.
        mutating func count(_ step: Step?, rule: Options.Rules, boundsTightened tightened: Int) {
            precondition(rule.rawValue.nonzeroBitCount == 1, "a firing belongs to exactly one rule")
            let index = Int(rule.rawValue.trailingZeroBitCount)
            while counts.count <= index { counts.append(0) }
            counts[index] += 1
            boundsTightened += tightened
            switch step {
            case .fixedColumn?, .emptyColumn?, .dominatedColumn?, .slackColumn?, .mergedColumn?: columnsRemoved += 1
            case .emptyRow?, .singletonRow?, .redundantRow?: rowsRemoved += 1
            case .duplicateRow(_, _, _, let lowerFromRemoved, let upperFromRemoved)?:
                // One firing of `.duplicateRows`: the row, and the ends the kept row took from it.
                rowsRemoved += 1
                rowBoundsTightened += (lowerFromRemoved ? 1 : 0) + (upperFromRemoved ? 1 : 0)
            case .forcingRow(_, _, let columns)?:
                // One firing of `.forcingRows`: the row, and every column it fixed.
                rowsRemoved += 1
                columnsRemoved += columns.count
            case .freeColumnSingleton?:
                // One firing of `.freeColumnSingletons`: the column and its row.
                rowsRemoved += 1
                columnsRemoved += 1
            case .doubleton?:
                // One firing of `.doubletonEquations`: the equation and the column it
                // defined. The ends its partner took over come in `boundsTightened`.
                rowsRemoved += 1
                columnsRemoved += 1
            case .relaxedRowSide?, nil: break               // a firing that removes nothing
            }
        }
    }

    public let outcome: Outcome
    public let original: CompiledLP
    public let reduced: CompiledLP
    /// The original column of each reduced column.
    public let columnOrigin: [Int32]
    /// The original row of each reduced row.
    public let rowOrigin: [Int32]
    /// The clique table of `reduced` (§7.9, PRB-02.5), in the reduced problem's column
    /// indices: the cliques that the rows of `reduced` are (`CliqueTable.addRows(of:)`) and
    /// the implications probing found, as edges between columns that are binary in
    /// `reduced`, merged (`CliqueTable.mergeEdges()`). There after every run of mode
    /// `.reduceMILP`, with or without `Rules.probing`, and then possibly empty; empty for a
    /// run that found the problem infeasible. `nil` in every other mode and for `identity`.
    public let cliqueTable: CliqueTable?
    /// Set when a column can improve the objective without bound: an empty column (rule 4),
    /// which is removed, or a dominated column (rule P4), which no row keeps from an infinite
    /// bound and which stays in `reduced`, in its rows. The model is unbounded if it has a
    /// feasible point and infeasible otherwise, so the caller still solves `reduced` to tell
    /// the two apart; `direction` is the sign of the ray on that column. The ray of the
    /// problem as given is `unboundedColumnRay()`: the column alone is one only where no
    /// slack column that rule P5 removed has to move with it.
    public let unboundedColumn: Int?
    public let unboundedDirection: Double
    /// What the run did. Empty for an infeasible result and for mode `.off`. A `.boundsOnly`
    /// result is an identity mapping and still counts firings and tightened bounds.
    public let statistics: Statistics
    /// True when a rule outside `Options.Rules.v01` fired (specification v0.2 §7.5): the
    /// reduced problem then needs the checks that v0.1's rules do not. False for an identity or
    /// an infeasible result.
    public let usedRulesBeyondV01: Bool
    /// Whether this result owes duals and bases a postsolve: false for a result of mode
    /// `.reduceMILP`, whatever its rules and its outcome (an infeasible one too), true
    /// otherwise (modes `.off`, `.boundsOnly`, `.full`, and `identity`). Since step
    /// MPR-01.6; nothing in the package reads it yet (the search of MPR-02 will).
    ///
    /// Mode `.reduceMILP` owes a primal postsolve only (`expandPrimal`): rule M1 tightens
    /// column bounds there and records no step, so nothing hands a dual that leans on such
    /// a bound back to the row that implied it. `expandDual` and the `expandBasis` family
    /// are not changed for it and do not refuse such a result: they return vectors of the
    /// original's shape (m duals; a basis of n + m statuses with m basic), and where M1 did
    /// not fire what they return for the same steps in mode `.full`. Where M1 fired, duals
    /// of the reduced problem can come back as no duals of the original, and a status
    /// `.atLower` or `.atUpper` then names the original's bound, not the tightened one the
    /// reduced vertex sits on (`ReduceMILPFindingTests`, two failing tests): the basis is
    /// a start for an engine, not an optimal basis.
    public let hasDualPostsolve: Bool

    let steps: [Step]
    /// The dual feasibility tolerance of the run: up to it the reduced cost of a column that
    /// a doubleton equation kept says nothing about the end the column leans on, where the
    /// removed column would get it larger (`settleDoubletonDual`, MPR-04.2).
    let dualFeasibility: Double
    /// The row of a step of rule P5 or P6 that was recorded on a row a doubleton equation
    /// had rewritten (MPR-03.6), by the step's index: the entries the primal postsolve sums
    /// instead of the compiled row's. Empty for every presolve without such a step.
    private let rowsAsRecorded: [Int: StepRow]
    /// Value of every removed column, indexed by original column; 0 for kept columns.
    private let removedValue: [Double]
    /// The fault this presolve's postsolve commits (specification v0.2 §13.1, step
    /// DEF-01.5); `nil`, none, unless a test asked for one in `Options.postsolveFault`.
    package var postsolveFault: Options.PostsolveFault? = nil
    /// The working state before each step and after the last (specification v0.2 §13.1,
    /// step DEF-01.7): `stepCount + 1` entries, `nil` unless the run was asked to keep them
    /// (`Options.keepsSnapshots`) and could: mode `.full`, steps × (m + n) within
    /// `CoreConstants.snapshotBudget`, no doubleton equation among the steps.
    package var snapshots: [Snapshot]? = nil
    /// Set for an answer of `.solved` that is to be asked again (§13.17 item 101): the least objective, in the
    /// minimization form, that the duals of the run with rule P3 leave open, where the slack that its
    /// forcing rows gave up is worth more than `allowedForcedLoss(objective:)`. This presolve is then the
    /// run without the rule, if that run solved the problem alone too and its objective is the nearer one to this
    /// floor (`isNearer(_:than:to:)`), and the run with it otherwise. Neither is known to be the optimum: the
    /// run without the rule computes the same slack as a difference of rounded numbers, and is off
    /// by a part of it. `nil` for every other result.
    package var forcedFloor: Double? = nil
    /// Whether the run, one of mode `.reduceMILP`, worked with a bound of a continuous column that it
    /// computed and that its numbers do not know to a hundredth of the feasibility tolerance in the rows of
    /// the column (`PresolveWorkspace.hasWorkedWithACoarseEnd`, §13.17 item 100 (g)). Such a bound can be a little
    /// inside the model's: a point of the reduced problem is one of the model as before, and that the
    /// reduced problem has none, or no better one, says nothing of the model. `BranchAndBound` reads it
    /// where a search behind `presolve: .reduce` ends without a proved answer. False for an infeasible result, which is
    /// one only where the model's own rows show it or a run that computes no end finds it too (`verdict`), and
    /// in every other mode.
    package var restsOnCoarseEnds = false
    /// The number of steps the rules recorded; the postsolve undoes them last first.
    package var stepCount: Int { steps.count }

    /// The presolve of the steps from `first` on (specification v0.2 §13.1, step DEF-01.8,
    /// for `auditedExpand`): `problem`, the original's matrix with the working bounds, row
    /// bounds and costs from before step `first`, as its original, and the same reduced
    /// problem. A column that was not active then is a column fixed at 0 (its part is in
    /// the working row bounds already) and a row that was not active a redundant row, as
    /// steps before the others, so that the walks leave both alone: value 0, dual 0, the
    /// logical basic. The fault of `postsolveFault` stays on its step.
    func tail(fromStep first: Int, of problem: CompiledLP, columnActive: [Bool], rowActive: [Bool]) -> Presolve {
        var tailSteps: [Step] = []
        var values = removedValue
        for j in 0..<original.n where !columnActive[j] {
            tailSteps.append(.fixedColumn(column: j, value: 0))
            values[j] = 0
        }
        for i in 0..<original.m where !rowActive[i] { tailSteps.append(.redundantRow(row: i)) }
        let shift = tailSteps.count - first
        tailSteps.append(contentsOf: steps[first...])
        var recorded: [Int: StepRow] = [:]
        for (index, row) in rowsAsRecorded where index >= first { recorded[index + shift] = row }
        var result = Presolve(
            outcome: .reduced, original: problem, reduced: reduced, columnOrigin: columnOrigin, rowOrigin: rowOrigin,
            steps: tailSteps, removedValue: values, unboundedColumn: nil, unboundedDirection: 0,
            statistics: statistics, usedRulesBeyondV01: usedRulesBeyondV01, hasDualPostsolve: hasDualPostsolve,
            rowsAsRecorded: recorded)
        if case .flipDual(let step)? = postsolveFault, step >= first {
            result.postsolveFault = .flipDual(step: step + shift)
        }
        return result
    }

    public var removedRows: Int { original.m - reduced.m }
    public var removedColumns: Int { original.n - reduced.n }

    /// True when the reduced problem has the original's rows and columns.
    public var isIdentityMapping: Bool { steps.isEmpty }

    enum Step: Sendable {
        case fixedColumn(column: Int, value: Double)
        case emptyColumn(column: Int, value: Double, status: BasisStatus)
        case emptyRow(row: Int)
        case singletonRow(row: Int, column: Int, coefficient: Double, tightenedLower: Bool, tightenedUpper: Bool)
        /// Rule P2: the row could not bind and was removed. Postsolve: dual 0, logical basic.
        case redundantRow(row: Int)
        /// Rule P2: one side of the row could not bind and became infinite in the reduced
        /// problem (`upper`: the upper side). Postsolve: nothing for values and duals; a
        /// nonbasic logical of an equality row is `.fixed`.
        case relaxedRowSide(row: Int, upper: Bool)
        /// Rule P3: the row was forcing at its upper side (`atUpper`) or at its lower one, and
        /// was removed with every column that was active in it; `columns` lists them in
        /// ascending order, each with the bound it was fixed at. Postsolve: each column takes
        /// that bound and is nonbasic there (`.atLower`, `.atUpper`; never `.fixed`); the row
        /// gets the dual of `forcingDual(row:atUpper:columns:y:objective:)`.
        case forcingRow(row: Int, atUpper: Bool, columns: [ForcedColumn])
        /// Rule P4: nothing kept the column off one of its bounds (no cost and no row), and
        /// it was removed at that bound, `value`: the working upper bound (`atUpper`) or the
        /// working lower one. Postsolve: the column takes `value` and is nonbasic there
        /// (`.atLower`, `.atUpper`; `.fixed` where the original bounds are equal); nothing
        /// for the duals (`PresolveRules+DominatedColumns.swift` says why).
        case dominatedColumn(column: Int, value: Double, atUpper: Bool)
        /// Rule P5: the column was a slack of row `row` (continuous, no cost, in that row
        /// alone, with the entry `coefficient`, finite and not 0) and was removed; the row
        /// was widened by the column's range. `lower`, `upper` are the column's working
        /// bounds and `rowLower`, `rowUpper` the row's working bounds as they were when the
        /// rule ran, before the widening (the proof's T8: the postsolve is for the bounds the
        /// problem has then). `PresolveRules+SlackColumns.swift` has the rule.
        case slackColumn(
            column: Int, row: Int, coefficient: Double, lower: Double, upper: Double, rowLower: Double,
            rowUpper: Double)
        /// Rule P6: the column was a free column singleton of the equality row `row`
        /// (continuous, no bounds, in that row alone, with the entry `coefficient`, finite
        /// and not 0), and the column and the row were removed together. `cost` is the
        /// working cost of the column and `rhs` the working bound of the row (`rl = ru`) as
        /// they were when the rule ran: an earlier firing of the rule may have changed the
        /// cost, and earlier substitutions the bound.
        /// `PresolveRules+FreeColumnSingletons.swift` has the rule.
        case freeColumnSingleton(column: Int, row: Int, coefficient: Double, cost: Double, rhs: Double)
        /// Rule P7: row `removed` was `ratio` times row `kept` over the columns the two had
        /// (`ratio` finite and not 0; to the merge test of
        /// `PresolveRules+DuplicateRows.swift`) and was merged into it: the kept row took
        /// the tighter end on each side, and the removed row left. `lowerFromRemoved`,
        /// `upperFromRemoved`: whether the lower, the upper end of the merged row is the
        /// removed row's (its bound over `ratio`; for a negative ratio its upper bound
        /// makes the lower end). Postsolve: nothing for the values; the merged row's dual
        /// y goes to the removed row as `y / ratio` where the end it leans on was the
        /// removed row's, and stays on the kept row otherwise.
        case duplicateRow(kept: Int, removed: Int, ratio: Double, lowerFromRemoved: Bool, upperFromRemoved: Bool)
        /// Rule P8, the merge: column `removed` was `ratio` times column `kept` over the
        /// rows the two had (`ratio` finite and not 0), at `ratio` times its cost, and was
        /// merged into it: the kept column became `z = x_kept + ratio·x_removed` with the
        /// merged bounds, and the removed column left. No row bound, no cost and no
        /// objective constant changed. `keptLower`, `keptUpper`, `removedLower`,
        /// `removedUpper` are the working bounds of the two columns as they were when the
        /// rule ran, after `normalizeBounds` (so each pair is in order); the merged range
        /// is computed from them again where it is needed
        /// (`PresolveWorkspace.mergedBounds(keptLower:keptUpper:removedLower:removedUpper:ratio:)`).
        /// Postsolve: the value of z is split between the two columns
        /// (`splitMergedColumn(z:keptLower:keptUpper:removedLower:removedUpper:ratio:)`);
        /// nothing for the duals. `PresolveRules+DuplicateColumns.swift` has the rule.
        case mergedColumn(
            kept: Int, removed: Int, ratio: Double, keptLower: Double, keptUpper: Double, removedLower: Double,
            removedUpper: Double)
        /// Doubleton equations (v0.2 §7.8, group MPR-03): the equation `row`, which had the
        /// two columns `removed` (x_j) and `kept` (x_k) left, left the problem together
        /// with x_j, written as `x_j = p − q·x_k` into the other rows of x_j, the cost and
        /// the bounds of x_k. `record` has everything else the rule read and decided.
        case doubleton(row: Int, removed: Int, kept: Int, record: DoubletonRecord)
    }

    /// What a `.doubleton` step keeps beside its row and its two columns: the numbers the
    /// rule read when it fired, as the working problem had them then (an entry that an
    /// earlier substitution changed is recorded as changed), and what it decided. The
    /// primal postsolve reads the first six; the rest is for the duals and the basis
    /// (MPR-04).
    struct DoubletonRecord: Sendable, Equatable {
        /// a_j: the entry of the removed column in the row.
        let removedCoefficient: Double
        /// a_k: the entry of the kept column in the row.
        let keptCoefficient: Double
        /// b: the bound of the row, both of its sides.
        let rhs: Double
        /// p of the substitution made: `fl(b / a_j)`; for two integer columns the whole
        /// number that is.
        let constant: Double
        /// q of the substitution made: `fl(a_k / a_j)`; for two integer columns the whole
        /// number that is.
        let ratio: Double
        /// Whether both columns are integer.
        let integral: Bool
        /// c_j: the working cost the removed column left with.
        let cost: Double
        /// The entries of the removed column in the other rows that were active, as the
        /// working matrix had them, in the column's order; stored zeros left out.
        let column: [DoubletonEntry]
        /// The working bounds the removed column left with.
        let removedLower: Double
        let removedUpper: Double
        /// The working bounds the kept column had before the step (MPR-04.3: where the
        /// kept column comes back on a bound of its own, its status is read against these).
        let keptLower: Double
        let keptUpper: Double
        /// The working bounds the kept column has after the step, after
        /// `normalizeBounds`: where the two are equal its box in the problem after the
        /// step is one value, and no status names the end it rests on (MPR-04.3).
        let keptLowerAfter: Double
        let keptUpperAfter: Double
        /// Whether the lower bound of the kept column after the step is the end a bound of
        /// the removed column gave it (`false`: its own bound, also where the two agree).
        let lowerFromRemoved: Bool
        /// The same for the upper bound.
        let upperFromRemoved: Bool
    }

    /// A row as the working matrix had it when a step was recorded: its columns and the
    /// entries there, in the order of the row view (`PresolveWorkspace.entries(ofRow:)`),
    /// the columns that had left the problem by then among them.
    struct StepRow: Sendable, Equatable {
        let columns: [Int32]
        let values: [Double]
    }

    /// One entry of a column that a doubleton equation removed: a row and the entry there.
    struct DoubletonEntry: Sendable, Equatable {
        let row: Int
        let coefficient: Double
    }

    /// Which branch of `splitMergedColumn(z:keptLower:keptUpper:removedLower:removedUpper:ratio:)`
    /// gave the two values.
    enum MergedSplit: Sendable, Equatable {
        /// z was at or below the finite lower end of the merged range: both columns are on
        /// the bounds that compose that end.
        case lowerEnd
        /// z was at or above the finite upper end: both on the bounds that compose it.
        case upperEnd
        /// The removed column is on its finite bound nearest zero (at 0 where it has none)
        /// and the kept column has the rest, inside its bounds.
        case removedAtItsBound
        /// The rest left the kept column's bounds below: the kept column is on its lower
        /// bound and the removed column has the quotient, clamped into its bounds.
        case keptAtLower
        /// The same above: the kept column is on its upper bound.
        case keptAtUpper
        /// z was not a number: both values are NaN.
        case notANumber
    }

    /// The value z of a column that rule P8 merged, split again between the kept column
    /// x_j in `[keptLower, keptUpper]` and the removed one x_k in
    /// `[removedLower, removedUpper]`, with λ = `ratio` and `z = x_j + λ·x_k`; and the
    /// branch that gave the two values. One function for the point (`expandPrimal`), for
    /// the statuses (`expandBasis`) and for the rule's own test of a merged column without
    /// bounds (`PresolveWorkspace.freeMergeSplitsOntoBounds`).
    ///
    /// 1. With the merged range `[L, U]` computed from the four bounds as the rule computed
    ///    it (`PresolveWorkspace.mergedBounds`, the same doubles): a z at or below a finite
    ///    L gives the two bounds that compose L, exactly (x_j's lower bound, and x_k's
    ///    lower bound for λ > 0, its upper one for λ < 0); a z at or above a finite U the
    ///    two that compose U. L is asked first. No tolerance: a point that misses the
    ///    merged range by what its solver allows comes back on the bounds, and the rows
    ///    then see it moved by that much and no more.
    /// 2. Any other z: x_k on its finite bound nearest zero (of two equally near, the
    ///    lower; 0 where it has none) and `x_j = fl(z − fl(λ·x_k))`, when that is inside
    ///    x_j's bounds.
    /// 3. Otherwise x_j on the bound it left through and `x_k = fl((z − x_j)/λ)`, clamped
    ///    into x_k's bounds (the clamp of the slack's value, PRE-10.3: exact arithmetic has
    ///    the quotient inside, a double comes out a rounding beyond in about 2% of the
    ///    splits; exact arithmetic before the build, part 6).
    ///
    /// Over the rationals the two values are in their boxes and sum to z for every z of the
    /// merged range (`split_mid`, `split_pos_low`, `split_pos_up`, `split_neg_low`,
    /// `split_neg_up` in `DuplicateColumnsMerge.lean`), and at an end they are the bounds
    /// that compose it (`split_end_pos_lower`, `split_end_pos_upper`, `split_end_neg_lower`,
    /// `split_end_neg_upper`, which need x_j's bounds in order: `split_end_needs_box_j`;
    /// the step carries bounds that `normalizeBounds` judged). In doubles, whatever z is (a
    /// NaN apart): **both values are inside their bounds, exactly**, and
    /// `x_j + λ·x_k` is z to the rounding of the values (8.9e-16 for values up to 1,
    /// 1.4e-11 up to 1e4, measured), or to what the clamp took where z is outside the
    /// merged range.
    ///
    /// A z that is not a number gives NaN for both, so that it stays visible. An infinite
    /// z follows the branches: the bounds of an end where the range has that end,
    /// otherwise the infinity on the column without a bound on that side.
    ///
    /// O(1). No tolerance: comparisons of doubles and nothing else.
    ///
    /// - Precondition: `ratio` is finite and not 0 (the ratio of a merge step).
    static func splitMergedColumn(
        z: Double, keptLower: Double, keptUpper: Double, removedLower: Double, removedUpper: Double, ratio: Double
    ) -> (kept: Double, removed: Double, branch: MergedSplit) {
        guard !z.isNaN else { return (.nan, .nan, .notANumber) }
        // 1. The ends of the merged range, from the same doubles as the rule's.
        if let range = PresolveWorkspace.mergedBounds(
            keptLower: keptLower, keptUpper: keptUpper, removedLower: removedLower, removedUpper: removedUpper,
            ratio: ratio)
        {
            if range.lower.isFinite && z <= range.lower {
                return (keptLower, ratio > 0 ? removedLower : removedUpper, .lowerEnd)
            }
            if range.upper.isFinite && z >= range.upper {
                return (keptUpper, ratio > 0 ? removedUpper : removedLower, .upperEnd)
            }
        }
        // 2. x_k on its finite bound nearest zero, x_j the rest.
        let removed = boundNearestZero(lower: removedLower, upper: removedUpper)
        let kept = z - ratio * removed
        // 3. x_j on the bound it left through, x_k the quotient, inside its bounds.
        func insideTheBounds(_ quotient: Double) -> Double {
            if quotient < removedLower { return removedLower }
            if quotient > removedUpper { return removedUpper }
            return quotient
        }
        if kept < keptLower { return (keptLower, insideTheBounds((z - keptLower) / ratio), .keptAtLower) }
        if kept > keptUpper { return (keptUpper, insideTheBounds((z - keptUpper) / ratio), .keptAtUpper) }
        return (kept, removed, .removedAtItsBound)
    }

    /// The status of a nonbasic column with the bounds `[lower, upper]` that is at `value`:
    /// `.fixed` for equal bounds, `.atLower` or `.atUpper` on a bound (the lower one asked
    /// first), `.free` for a column without bounds; a value that is on no bound of a
    /// column that has one gets `Basis.nonbasicStatus(lower:upper:)`, a hint.
    static func nonbasicStatus(at value: Double, lower: Double, upper: Double) -> BasisStatus {
        if lower == upper { return .fixed }
        if value == lower { return .atLower }
        if value == upper { return .atUpper }
        return Basis.nonbasicStatus(lower: lower, upper: upper)
    }

    /// The finite bound of `[lower, upper]` nearest zero: of two finite bounds the one of
    /// smaller magnitude, the lower one where the two are equally near; the finite one of
    /// one; 0 where neither is finite. The place `Basis.nonbasicStatus(lower:upper:)` names
    /// for a nonbasic column with these bounds.
    static func boundNearestZero(lower: Double, upper: Double) -> Double {
        if lower.isFinite && upper.isFinite { return Swift.abs(lower) <= Swift.abs(upper) ? lower : upper }
        if lower.isFinite { return lower }
        if upper.isFinite { return upper }
        return 0
    }

    /// One column that a forcing row fixed (rule P3), as the postsolve needs it.
    struct ForcedColumn: Sendable, Equatable {
        /// The original column.
        let column: Int
        /// Its entry `a_ij` in the forcing row, never 0.
        let coefficient: Double
        /// The value it was fixed at: the working bound that attains the row's activity bound.
        let value: Double
        /// Whether that bound is the column's lower one: `(coefficient > 0) == atUpper`.
        let atLower: Bool
    }

    /// Memberwise; `PresolveWorkspace.assemble()` is the one caller outside this file.
    init(
        outcome: Outcome, original: CompiledLP, reduced: CompiledLP, columnOrigin: [Int32],
        rowOrigin: [Int32], steps: [Step], removedValue: [Double], unboundedColumn: Int?,
        unboundedDirection: Double, statistics: Statistics = Statistics(), usedRulesBeyondV01: Bool = false,
        hasDualPostsolve: Bool = true, rowsAsRecorded: [Int: StepRow] = [:], cliqueTable: CliqueTable? = nil,
        dualFeasibility: Double = Tolerances.default.dualFeasibility
    ) {
        self.dualFeasibility = dualFeasibility
        self.cliqueTable = cliqueTable
        self.rowsAsRecorded = rowsAsRecorded
        self.outcome = outcome
        self.original = original
        self.reduced = reduced
        self.columnOrigin = columnOrigin
        self.rowOrigin = rowOrigin
        self.steps = steps
        self.removedValue = removedValue
        self.unboundedColumn = unboundedColumn
        self.unboundedDirection = unboundedDirection
        self.statistics = statistics
        self.usedRulesBeyondV01 = usedRulesBeyondV01
        self.hasDualPostsolve = hasDualPostsolve
    }

    /// The presolve that changes nothing.
    public static func identity(_ lp: CompiledLP) -> Presolve {
        Presolve(
            outcome: .reduced, original: lp, reduced: lp,
            columnOrigin: (0..<lp.n).map { Int32($0) }, rowOrigin: (0..<lp.m).map { Int32($0) },
            steps: [], removedValue: [Double](repeating: 0, count: lp.n), unboundedColumn: nil,
            unboundedDirection: 0)
    }

    // MARK: - Running the rules

    /// Presolves `lp` with the default `Options`.
    public static func run(_ lp: CompiledLP, tolerances: Tolerances = .default, mode: Mode = .full) -> Presolve {
        run(lp, tolerances: tolerances, mode: mode, options: Options())
    }

    /// Presolves `lp` with the rules and the pass limit of `options`.
    public static func run(
        _ lp: CompiledLP, tolerances: Tolerances = .default, mode: Mode = .full, options: Options
    ) -> Presolve {
        // A question that is never answered "stop" cannot end the run.
        guard let result = run(lp, tolerances: tolerances, mode: mode, options: options, stop: { false }) else {
            preconditionFailure("presolve stopped without being asked to")
        }
        return result
    }

    /// Presolves `lp`, asking `stop` before each pass over the problem and before the reduced
    /// problem is assembled (rule L1), with the rules and the pass limit of `options`: between two questions lie at most about three sweeps
    /// over the stored nonzeros. `nil` when the answer was yes; nothing is concluded then.
    ///
    /// The passes can run more than once, each time from the start and with `stop` asked as
    /// in the first: twice in a mode that removes (`.full`, `.reduceMILP`) when an implied free removal did not keep its
    /// promise (PRE-12.3) or a removed row no longer holds where such a column comes back, and
    /// up to three times in mode `.boundsOnly` when a row side that
    /// rule P2 freed is no longer implied by the final bounds (the repair of group PRE-22's
    /// review). A run that finds the problem infeasible is the answer, except where that rests
    /// on numbers the rules computed, and neither the rows as given nor a run without those
    /// rules say the same: the problem is then handed on as it was given (`verdict`). A run in mode
    /// `.full` that solves the problem alone on forcing rows whose slack its duals value at more than
    /// rounding runs once more without rule P3 (`askedWithoutForcingRows`).
    public static func run(
        _ lp: CompiledLP, tolerances: Tolerances = .default, mode: Mode = .full,
        options: Options = Options(), stop: () -> Bool
    ) -> Presolve? {
        if mode == .off { return identity(lp) }
        var workspace = PresolveWorkspace(lp, tolerances: tolerances, mode: mode, options: options)
        if let halt = workspace.runPasses(stop: stop) {
            switch halt {
            case .stopped: return nil
            case .infeasible(let reason): return verdict(reason, of: workspace, mode: mode, options: options, stop: stop)
            }
        }
        if stop() { return nil }
        // The promise of every implied free removal (PRE-12.3), asked once over the final
        // working bounds, and with it whether the rows that left because the bounds of such a
        // column imply them hold where it comes back. Where one does not hold (crossed bounds
        // of a row-mate were collapsed outside the box the test read, several row-mates that
        // left later each miss a bound within the tolerance and the misses add up, or a
        // coefficient makes more of a miss in a removed row than that row may be missed by),
        // the passes run again taking free columns only, and that run is the result. It has no
        // promise to keep: two runs at most.
        if !workspace.impliedFreePromisesHold() {
            workspace = PresolveWorkspace(lp, tolerances: tolerances, mode: mode, options: options)
            workspace.takesImpliedFree = false
            if let halt = workspace.runPasses(stop: stop) {
                switch halt {
                case .stopped: return nil
                case .infeasible(let reason): return verdict(reason, of: workspace, mode: mode, options: options, stop: stop)
                }
            }
            if stop() { return nil }
        }
        // The sides P2 freed in a run that keeps its rows (mode `.boundsOnly`,
        // `redundantRowsAsBounds()`), judged again over the final working bounds
        // (`rowsWithAFreedSideThatNoLongerHolds()`): a later rule can have moved a column
        // out of the box P2 judged, by a crossing inside the tolerance. Where every side
        // holds, which is every run without such a crossing, this run is the result,
        // unchanged. Where one does not, the passes run again from the start with those
        // rows kept, and that run is judged the same way; if it fails too, a third run
        // frees no row and has nothing to judge. Three runs at most. In a mode
        // that removes (`.full`, `.reduceMILP`) the check above has read them.
        if !workspace.removing {
            let lost = workspace.rowsWithAFreedSideThatNoLongerHolds()
            if !lost.isEmpty {
                workspace = PresolveWorkspace(lp, tolerances: tolerances, mode: mode, options: options)
                workspace.rowsKeptFromFreeing = lost
                if let halt = workspace.runPasses(stop: stop) {
                    switch halt {
                    case .stopped: return nil
                    case .infeasible(let reason): return verdict(reason, of: workspace, mode: mode, options: options, stop: stop)
                    }
                }
                if stop() { return nil }
                if !workspace.rowsWithAFreedSideThatNoLongerHolds().isEmpty {
                    workspace = PresolveWorkspace(lp, tolerances: tolerances, mode: mode, options: options)
                    workspace.freesRedundantRows = false
                    if let halt = workspace.runPasses(stop: stop) {
                        switch halt {
                        case .stopped: return nil
                        case .infeasible(let reason): return verdict(reason, of: workspace, mode: mode, options: options, stop: stop)
                        }
                    }
                    if stop() { return nil }
                }
            }
        }
        // The result of the run: with the clique table, in mode `.reduceMILP` (§7.9), the fault
        // its postsolve is to commit and the snapshots an audited run kept (§13.1, DEF-01.5
        // and DEF-01.7), which change nothing in the run.
        var result = workspace.assemble(withCliqueTable: true)
        result.postsolveFault = options.postsolveFault
        result.snapshots = workspace.snapshots()
        return mode == .full
            ? askedWithoutForcingRows(result, tolerances: tolerances, options: options, stop: stop) : result
    }

    /// `solved`, the result of a run in mode `.full`, asked for what its forcing rows gave up (rule P3; the
    /// postsolve part of `PresolveRules+ForcingRows.swift` says what that is).
    ///
    /// Where the run solved the problem alone, and its duals value the slack of these rows at more than
    /// `allowedForcedLoss(objective:)` (`floorOfForcedRows(at:duals:)`), the passes run once more without the rule.
    /// The result is that run, if it solved the problem alone too and ended nearer to the floor that the
    /// duals leave (`isNearer(_:than:to:)`), and `solved` otherwise. Both have the floor in `forcedFloor`, and an
    /// engine then solves the problem as given from the basis of the answer (`Simplex.withWhatForcingRowsGaveUp`).
    /// Where the second run leaves columns to an engine it is not handed on in the place of `solved`: the
    /// engine would start from nothing, while the basis of `solved` is one that uses the slack, and there
    /// would be no answer left if it failed.
    ///
    /// Every other result comes back as it is: `.reduced`, whose duals an engine has yet to find; `.infeasible`,
    /// which `verdict` has asked; and one with a column that improves without bound, which is no claim about an
    /// objective. `nil` when `stop` said yes. Beside the second run it costs a postsolve of the point and the
    /// duals, for an answer on forcing rows.
    private static func askedWithoutForcingRows(
        _ solved: Presolve, tolerances: Tolerances, options: Options, stop: () -> Bool
    ) -> Presolve? {
        guard case .solved = solved.outcome, solved.unboundedColumn == nil,
              solved.statistics.fired(.forcingRows) > 0
        else { return solved }
        let lp = solved.original
        let x = solved.expandPrimal([])
        guard let floor = solved.floorOfForcedRows(at: x, duals: solved.expandDual([])) else { return solved }
        var without = options
        without.rules.remove(.forcingRows)
        guard let again = run(lp, tolerances: tolerances, mode: .full, options: without, stop: stop) else { return nil }
        var result = solved
        if case .solved = again.outcome, again.unboundedColumn == nil,
           isNearer(lp.internalObjective(at: again.expandPrimal([])), than: lp.internalObjective(at: x), to: floor) {
            result = again
        }
        result.forcedFloor = floor
        return result
    }

    /// The result of a run of mode `mode` that found `lp` infeasible: nothing is reduced.
    static func infeasible(_ lp: CompiledLP, _ reason: String, mode: Mode) -> Presolve {
        let n = lp.n
        let m = lp.m
        return Presolve(
            outcome: .infeasible(reason), original: lp, reduced: lp,
            columnOrigin: (0..<n).map { Int32($0) }, rowOrigin: (0..<m).map { Int32($0) },
            steps: [], removedValue: [Double](repeating: 0, count: n), unboundedColumn: nil,
            unboundedDirection: 0, hasDualPostsolve: mode != .reduceMILP,
            // A run of mode `.reduceMILP` has a table: here the empty one, which claims
            // nothing about a problem that has no point.
            cliqueTable: mode == .reduceMILP ? CliqueTable() : nil)
    }

    // MARK: - Postsolve

    /// Maps a primal vector of the reduced problem to the original columns.
    ///
    /// A removed column takes the value it was removed with: a fixed column its value, an
    /// empty column the bound its cost prefers, a column that a forcing row fixed (rule P3)
    /// the bound recorded for it, the one that attains the row's activity bound, a dominated
    /// column (rule P4) the bound it was fixed at. O(n).
    ///
    /// A slack column (rule P5) has no recorded value: it takes the value that puts its row
    /// back between the row's bounds, from the point itself. The steps are walked in
    /// reverse, and for each slack the activity r of its row is summed over the columns
    /// that were in the problem when the rule took the slack (the kept columns and those
    /// removed after it: the row's working bounds of that moment hold the others), and
    /// `slackValue(activity:coefficient:lower:upper:rowLower:rowUpper:)` gives the value,
    /// which is always inside the column's working bounds. The point alone decides: this
    /// function has no statuses and no duals. With slack steps: O(n + steps + the stored
    /// entries of the slacks' rows), one array of `original.n` flags.
    ///
    /// A free column singleton (rule P6) has no recorded value either: it takes the one
    /// value that closes the equation it was removed with,
    /// `x_j = (b − Σ a_ik·x_k) / a_ij`, the sum over the columns the row had when the rule
    /// fired and b the row's bound of that moment (`freeSingletonValue(activity:coefficient:rhs:)`),
    /// in the same reverse walk as the slacks: a column of the row that was removed later
    /// has its value by then. The same cost: O(the stored entries of the rows removed).
    ///
    /// A column that rule P8 merged has the value z of the merged column, and the removed
    /// column none: z is split between the two in the same reverse walk
    /// (`splitMergedColumn(z:keptLower:keptUpper:removedLower:removedUpper:ratio:)`, which
    /// says what holds of the two values: inside both columns' bounds exactly, and
    /// `x_j + λ·x_k = z` to a rounding). The kept column can have left later with a value
    /// of its own, which is then the z that is split. O(1) per merge.
    ///
    /// A column that a doubleton equation removed (§7.8, MPR-03.6) takes the value its
    /// equation gives it from its partner's, `doubletonValue(kept:record:)`, in the same
    /// reverse walk: the partner can itself have left later, by another doubleton (a
    /// chain) or by any other rule, and has its value by then. O(1) per step.
    ///
    /// The steps of P5 and P6 sum their row "as it was": where a doubleton equation had
    /// rewritten the row before the step was recorded, over the entries the row had then
    /// (`rowsAsRecorded`), not over the compiled ones.
    public func expandPrimal(_ x: [Double]) -> [Double] {
        if isIdentityMapping { return x }
        var full = removedValue
        for (k, origin) in columnOrigin.enumerated() { full[Int(origin)] = x[k] }
        expandRowDefinedValues(&full, branch: { _ in })
        return full
    }

    /// The values of the columns that take theirs from a row, written into `full`, which
    /// holds the reduced point and the recorded values of the other removed columns: the
    /// slack columns that rule P5 removed and the free column singletons that rule P6
    /// removed.
    ///
    /// `branch` is told the branch of every split of a merged column (rule P8), in the
    /// order the merge steps are undone, last recorded first: the basis expansion reads
    /// them, so that statuses and values agree.
    private func expandRowDefinedValues(_ full: inout [Double], branch: (MergedSplit) -> Void) {
        undoRowDefinedColumns(
            &full,
            slack: { activity, coefficient, lower, upper, rowLower, rowUpper in
                Self.slackValue(
                    activity: activity, coefficient: coefficient, lower: lower, upper: upper,
                    rowLower: rowLower, rowUpper: rowUpper)
            },
            freeSingleton: { activity, coefficient, rhs in
                Self.freeSingletonValue(activity: activity, coefficient: coefficient, rhs: rhs)
            },
            merged: { z, keptLower, keptUpper, removedLower, removedUpper, ratio in
                let split = Self.splitMergedColumn(
                    z: z, keptLower: keptLower, keptUpper: keptUpper, removedLower: removedLower,
                    removedUpper: removedUpper, ratio: ratio)
                branch(split.branch)
                return (split.kept, split.removed)
            },
            doubleton: { kept, record in Self.doubletonValue(kept: kept, record: record) })
    }

    /// The directions of the columns that take theirs from a row, written into `full`,
    /// which holds a direction of the reduced problem and 0 on the other removed columns
    /// (they were removed with one value and do not move): the slack columns of rule P5 and
    /// the free column singletons of rule P6.
    private func expandRowDefinedRays(_ full: inout [Double]) {
        undoRowDefinedColumns(
            &full,
            slack: { activity, coefficient, _, _, rowLower, rowUpper in
                Self.slackRay(activity: activity, coefficient: coefficient, rowLower: rowLower, rowUpper: rowUpper)
            },
            freeSingleton: { activity, coefficient, _ in
                Self.freeSingletonRay(activity: activity, coefficient: coefficient)
            },
            merged: { direction, keptLower, keptUpper, removedLower, removedUpper, ratio in
                Self.mergedColumnRay(
                    direction: direction, keptLower: keptLower, keptUpper: keptUpper, removedLower: removedLower,
                    removedUpper: removedUpper, ratio: ratio)
            },
            doubleton: { kept, record in Self.doubletonRay(kept: kept, record: record) })
    }

    /// The value of a column that a doubleton equation removed, from the value of its
    /// partner (MPR-03.6; `D1_row_iff`, `D5b_expand` in `DoubletonEquations.lean`), with the
    /// numbers the step recorded when it fired:
    ///
    /// - a continuous column: `x_j = (b − a_k·x_k) / a_j`, the numerator by one fused
    ///   operation. The equation is closed to the rounding of the numerator and of the
    ///   quotient, about 2⁻⁵² of `|b| + |a_k·x_k|`. The other rows of x_j were rewritten
    ///   with the rounded p and q, so they see this value off by about as much;
    /// - two integer columns: `x_j = p̂ − q̂·x_k`, the whole numbers the rule decided on, by
    ///   one fused operation and **not rounded afterwards**: a whole x_k gives a whole x_j,
    ///   exactly, and an x_k that is off a whole number by δ gives an x_j off by `|q̂|·δ`.
    ///   The equation as given is then missed by what the integrality test of the rule
    ///   allowed, `|a_j|·(|q − q̂|·|x_k| + |p − p̂|)` (D8), at most the feasibility tolerance
    ///   over the box of x_k; the other rows hold as the reduced problem has them.
    ///
    /// Nothing is clamped to the bounds of x_j. With x_k inside the box it had after the
    /// step, x_j is inside its own bounds to within the feasibility tolerance (or a few units
    /// in the last place of a bound for which that is more): the rule computed x_j at both
    /// ends of that box with this formula before it made the step (MPR-03.4, `.precision`).
    /// An x_k that lies outside its box by δ, as an engine may leave it, brings x_j outside by
    /// up to `|q|·δ` more, and along a chain by the product of the ratios (`E1_move`,
    /// `E2_step` in `DoubletonErrors.lean`): the rule makes a step only where that stays
    /// small (`CoreConstants.doubletonGrowthLimit`), and nothing here repairs it.
    static func doubletonValue(kept x: Double, record: DoubletonRecord) -> Double {
        doubletonValue(
            kept: x, removedCoefficient: record.removedCoefficient, keptCoefficient: record.keptCoefficient,
            rhs: record.rhs, constant: record.constant, ratio: record.ratio, integral: record.integral)
    }

    /// The one formula: what the postsolve computes, and what the rule judged before it made
    /// the step (`PresolveWorkspace.Doubleton.removedValue(at:)`).
    static func doubletonValue(
        kept x: Double, removedCoefficient: Double, keptCoefficient: Double, rhs: Double, constant: Double,
        ratio: Double, integral: Bool
    ) -> Double {
        if integral { return constant.addingProduct(-ratio, x) }
        return rhs.addingProduct(-keptCoefficient, x) / removedCoefficient
    }

    /// The direction of a column that a doubleton equation removed, from the direction of
    /// its partner: the homogeneous form of `doubletonValue`, `−a_k·d_k / a_j` (two integer
    /// columns: `−q̂·d_k`), which keeps the equation along the ray.
    static func doubletonRay(kept direction: Double, record: DoubletonRecord) -> Double {
        if record.integral { return -record.ratio * direction }
        return -(record.keptCoefficient * direction) / record.removedCoefficient
    }

    /// The walk that the point and the ray share: the steps in reverse, and for each column
    /// that a rule removed without a value of its own (a slack of rule P5, a free column
    /// singleton of rule P6) the entry its closure gives, written to that column. The
    /// closure gets r, the row of the column summed in `full` over the columns that were in
    /// the problem when the rule took the column, and the other numbers of the step:
    /// `slack(r, a, lower, upper, rowLower, rowUpper)`, `freeSingleton(r, a, rhs)`.
    ///
    /// One walk for both rules, because each reads values the other writes: a slack that
    /// was taken after a free singleton's row left, and that is a column of that row, has
    /// its value only once its own step is undone, which is before the singleton's; and a
    /// singleton taken after a slack of its row is in the problem when that slack was
    /// taken, and has its value before the slack's step is undone. Nothing happens, and
    /// nothing is allocated, when no step of the three kinds was recorded.
    ///
    /// A merged column (rule P8) is undone in the same walk: `merged(z, keptLower,
    /// keptUpper, removedLower, removedUpper, ratio)` gets the entry of the kept column,
    /// which is the merged column's (the reduced one, or what a step recorded later and
    /// undone before gave it: a value it left with, a slack's value, the share of a later
    /// merge), and returns the entries of the kept and of the removed column. So a slack or
    /// a free column singleton taken before the merge sums its row over both columns, and
    /// one taken after it over the merged one, the removed column not being present yet.
    private func undoRowDefinedColumns(
        _ full: inout [Double],
        slack: (
            _ activity: Double, _ coefficient: Double, _ lower: Double, _ upper: Double, _ rowLower: Double,
            _ rowUpper: Double
        ) -> Double,
        freeSingleton: (_ activity: Double, _ coefficient: Double, _ rhs: Double) -> Double,
        merged: (
            _ z: Double, _ keptLower: Double, _ keptUpper: Double, _ removedLower: Double, _ removedUpper: Double,
            _ ratio: Double
        ) -> (kept: Double, removed: Double),
        doubleton: (_ kept: Double, _ record: DoubletonRecord) -> Double
    ) {
        let hasOne = steps.contains { step in
            if case .slackColumn = step { return true }
            if case .freeColumnSingleton = step { return true }
            if case .mergedColumn = step { return true }
            if case .doubleton = step { return true }
            return false
        }
        guard hasOne else { return }
        // Which columns were in the problem when the step now undone was recorded: the kept
        // ones, and those whose removal has been undone already (it was recorded later).
        var present = [Bool](repeating: false, count: original.n)
        for origin in columnOrigin { present[Int(origin)] = true }
        let aT = original.aT
        // The row of a step summed over the columns that were in the problem then: the
        // compiled row, or, where a doubleton equation had rewritten the row before the
        // step was recorded, the entries it had at that moment (`rowsAsRecorded`).
        func rowSum(_ index: Int, _ row: Int, _ full: [Double], _ present: [Bool]) -> Double {
            var activity = 0.0
            if let recorded = rowsAsRecorded[index] {
                for (position, column) in recorded.columns.enumerated() where present[Int(column)] {
                    activity += recorded.values[position] * full[Int(column)]
                }
            } else {
                for p in aT.colStart[row]..<aT.colStart[row + 1] where present[Int(aT.rowIndex[p])] {
                    activity += aT.values[p] * full[Int(aT.rowIndex[p])]
                }
            }
            return activity
        }
        for index in steps.indices.reversed() {
            let step = steps[index]
            switch step {
            case .fixedColumn(let column, _), .emptyColumn(let column, _, _), .dominatedColumn(let column, _, _):
                present[column] = true
            case .forcingRow(_, _, let columns):
                for forced in columns { present[forced.column] = true }
            case .mergedColumn(
                let kept, let removed, let ratio, let keptLower, let keptUpper, let removedLower, let removedUpper):
                // Rule P8, the merge: the entry of the kept column is the merged column's,
                // and is split between the two; the removed column was in the problem
                // before this step.
                let parts = merged(full[kept], keptLower, keptUpper, removedLower, removedUpper, ratio)
                full[kept] = parts.kept
                full[removed] = parts.removed
                present[removed] = true
            case .emptyRow, .singletonRow, .redundantRow, .relaxedRowSide, .duplicateRow:
                continue
            case .slackColumn(let column, let row, let coefficient, let lower, let upper, let rowLower, let rowUpper):
                // r: the row without the slack, over the columns it had then. (The slack
                // itself is not present yet; a slack of the same row taken earlier is not
                // either, and its range is in `rowLower`, `rowUpper`.)
                let activity = rowSum(index, row, full, present)
                full[column] = slack(activity, coefficient, lower, upper, rowLower, rowUpper)
                present[column] = true
            case .freeColumnSingleton(let column, let row, let coefficient, _, let rhs):
                // The row without the singleton, over the columns it had when the rule
                // fired: the kept ones and those removed later, whose steps are undone. A
                // column that left before is not in the sum; `rhs` holds its product.
                let activity = rowSum(index, row, full, present)
                full[column] = freeSingleton(activity, coefficient, rhs)
                present[column] = true
            case .doubleton(_, let removed, let kept, let record):
                // A doubleton equation: the removed column takes what the equation gives
                // it from its partner, which is in the problem or has its value by now
                // (it left later). The column was in the problem before this step.
                full[removed] = doubleton(full[kept], record)
                present[removed] = true
            }
        }
    }

    /// The value of a free column singleton that rule P6 removed with its row: the one value
    /// that closes the row, `(b − r) / a`, with r the row summed over the columns it had
    /// when the rule fired, b the bound the step carries and a the singleton's entry
    /// (`expand_satisfies_row`, `row_defines_column` in `FreeColumnSingletons.lean`).
    ///
    /// No tolerance and no bound to stay in: the column is free. In doubles the row is
    /// closed up to the rounding of the sum r, of the difference and of the quotient: with
    /// n entries in the row, about (n + 4)·2⁻⁵³ of the sum of the magnitudes of the row's
    /// terms and of b (the header of `PresolveRules+FreeColumnSingletons.swift` has what
    /// was measured). Nothing checks the equation afterwards: a tiny entry gives a huge
    /// value, which is the value the row asks for; a quotient that overflows is that
    /// infinity, and a NaN in the point comes back as a NaN.
    ///
    /// - Precondition: `a` is finite and not 0 (the entry of a free singleton).
    static func freeSingletonValue(activity r: Double, coefficient a: Double, rhs b: Double) -> Double {
        (b - r) / a
    }

    /// The direction a free column singleton that rule P6 removed takes in a ray: `−rho / a`,
    /// with `rho` the direction of its row over the columns the row had when the rule
    /// fired. It is the one direction that keeps the equation (`ray_keeps_row`,
    /// `ray_is_forced`), and with it a direction improves the problem as given exactly when
    /// it improves the reduced one (`ray_objective`, `ray_improves_iff`).
    static func freeSingletonRay(activity rho: Double, coefficient a: Double) -> Double {
        -rho / a
    }

    /// One side of a row widened by a slack, as `PresolveWorkspace.widen` computes it:
    /// `fl(bound − fl(a·columnBound))`, a side that is not finite as it is. The same two
    /// operations on the same doubles, so the same bits as the reduced problem's bound.
    static func widenedBound(_ bound: Double, coefficient: Double, columnBound: Double) -> Double {
        bound.isFinite ? bound - coefficient * columnBound : bound
    }

    /// The value of a slack column that rule P5 removed (the proof's T3, `slack_value_good`:
    /// the rule has no hole), from r, the activity of its row without it.
    ///
    /// The row `rowLower ≤ r + a·x ≤ rowUpper` with `lower ≤ x ≤ upper` was replaced by the
    /// widened row `wl ≤ r ≤ wu` (for a > 0: `wl = rowLower − a·upper`, supplied by `upper`,
    /// and `wu = rowUpper − a·lower`, supplied by `lower`; the other way round for a < 0).
    /// The proof's rule, in four stages:
    ///
    /// 1. r at a finite widened bound (the lower one asked first): the bound of x that
    ///    supplied it (`wLo_hit`, `wHi_hit`: with that bound the row is at its own bound);
    /// 2. else a finite bound of x that keeps the row, the lower one first;
    /// 3. else `(rowLower − r) / a` when `rowLower` is finite, else `(rowUpper − r) / a`:
    ///    reached only when no bound of x keeps the row, and then inside the bounds
    ///    (`step3_good`);
    /// 4. else 0, reached exactly when all four bounds are infinite (`step4_iff`).
    ///
    /// In doubles r misses the widened bounds by its own rounding, and a reduced point may
    /// miss them by the tolerance of whoever computed it. What holds whatever r is (a NaN
    /// apart): **the value is inside `[lower, upper]`, exactly**, and a bound of the column
    /// is preferred to a quotient. How, with no tolerance:
    ///
    /// - stage 1 asks `r ≤ wl` and `r ≥ wu`, not equality: a point at or beyond a widened
    ///   bound takes the supplying bound, and the row is then missed by what the point
    ///   missed the widened row by, and no more. `wl`, `wu` are computed as the rule
    ///   computed them (`widenedBound`), so they are the reduced problem's own doubles;
    /// - stage 2 asks `rowLower ≤ fl(r + fl(a·bound)) ≤ rowUpper`. For r just inside a
    ///   widened bound the supplying bound passes it (rounding is monotone: `r ≥ nextUp(wl)`
    ///   is above the exact `rowLower − p`, so `fl(r + p) ≥ rowLower`), unless the row's
    ///   other side is in the way by rounding (an equation);
    /// - stage 3's quotient is clamped into `[lower, upper]`: exact arithmetic has it
    ///   inside, a double can come out one unit in the last place beyond. For an equation
    ///   whose r is a rounding inside a widened bound this is where the value comes from:
    ///   the supplying bound less that rounding over a, or the bound itself;
    /// - past stage 3 (a NaN among the numbers) a finite bound, else 0.
    ///
    /// A NaN quotient (a NaN in the point) is returned as it is and stays visible. A
    /// quotient that overflows where the column has no bound is that infinity: no double
    /// says the value.
    ///
    /// O(1). No tolerance: comparisons of doubles and nothing else.
    ///
    /// - Precondition: `a` is finite and not 0 (the entry of a slack).
    static func slackValue(
        activity r: Double, coefficient a: Double, lower: Double, upper: Double, rowLower: Double, rowUpper: Double
    ) -> Double {
        let supplierOfLower = a > 0 ? upper : lower
        let supplierOfUpper = a > 0 ? lower : upper
        let widenedLower = widenedBound(rowLower, coefficient: a, columnBound: supplierOfLower)
        let widenedUpper = widenedBound(rowUpper, coefficient: a, columnBound: supplierOfUpper)
        // Stage 1. A finite widened bound has a finite supplier.
        if widenedLower.isFinite && r <= widenedLower { return supplierOfLower }
        if widenedUpper.isFinite && r >= widenedUpper { return supplierOfUpper }
        // Stage 2.
        func keepsTheRow(_ bound: Double) -> Bool {
            let whole = r + a * bound
            return rowLower <= whole && whole <= rowUpper
        }
        if lower.isFinite && keepsTheRow(lower) { return lower }
        if upper.isFinite && keepsTheRow(upper) { return upper }
        // Stage 3, clamped into the column's bounds.
        func insideTheBounds(_ quotient: Double) -> Double {
            if quotient < lower { return lower }
            if quotient > upper { return upper }
            return quotient
        }
        if rowLower.isFinite { return insideTheBounds((rowLower - r) / a) }
        if rowUpper.isFinite { return insideTheBounds((rowUpper - r) / a) }
        // Stage 4: nothing is finite. (With a NaN among the numbers: a finite bound first.)
        if lower.isFinite { return lower }
        if upper.isFinite { return upper }
        return 0
    }

    /// The direction a slack column that rule P5 removed takes in a ray, `slackRay` in
    /// `SlackColumns.lean`: `rho` is the direction of the slack's row over the columns the
    /// row had when the rule took the slack, `a` the slack's entry, `rowLower`, `rowUpper`
    /// the row's bounds as they were then.
    ///
    ///     0        where rho keeps the row's own recession: rowLower finite asks 0 ≤ rho,
    ///              rowUpper finite asks rho ≤ 0
    ///     −rho/a   otherwise: the slack cancels the row's motion, rho + a·(−rho/a) = 0
    ///              (`slack_ray_row_zero`)
    ///
    /// Where rho is a recession direction of the widened row, that value keeps the row's
    /// recession and the slack's own: it moves only towards a side on which the slack has
    /// no bound, which is the side whose widened bound is infinite (`slack_ray_good`, both
    /// signs of a, every pattern of infinite bounds).
    ///
    /// The comparisons are with 0 exactly, as in the proof: the function has no tolerance to
    /// read, and the specification gives it none. A rho that is a rounding on the wrong side
    /// of 0, where the exact one is 0, is so cancelled too, and the slack then moves by that
    /// rounding over |a|, also where it has a bound on that side: the ray check of the
    /// caller reads that excess like any other. A rho that is not a number comes back as
    /// one where the row has a finite bound.
    static func slackRay(activity rho: Double, coefficient a: Double, rowLower: Double, rowUpper: Double) -> Double {
        let keepsLower = !rowLower.isFinite || rho >= 0
        let keepsUpper = !rowUpper.isFinite || rho <= 0
        if keepsLower && keepsUpper { return 0 }
        return -rho / a
    }

    /// The direction of a column that rule P8 merged, split between the kept column x_j
    /// and the removed one x_k (`z = x_j + λ·x_k`, the step's bounds): a direction `dz` of z
    /// goes to x_j where x_j has no bound on the side it moves to, `(dz, 0)` (`ray_j` in
    /// `DuplicateColumnsMerge.lean`); otherwise to x_k, `(0, dz/λ)`, where x_k has no bound
    /// on the side `dz/λ` moves to: its upper side for `dz/λ > 0`, its lower one for
    /// `dz/λ < 0` (`ray_k`, `ray_sign_pos`, `ray_sign_neg`, `ray_carried_pos`,
    /// `ray_carried_neg`). Either way every row and the objective see `dz` (an exact pair
    /// with costs in the ratio). Where neither column can carry it, the merged column had
    /// a bound on that side and `dz` is no recession direction of the reduced problem:
    /// x_j is given the direction all the same, `(dz, 0)`, and the ray check of the caller
    /// refuses it at x_j's bound. A `dz` of 0 gives (0, 0); one that is not a number stays
    /// on x_j. "No bound" is asked of the infinity exactly; no tolerance. O(1).
    static func mergedColumnRay(
        direction dz: Double, keptLower: Double, keptUpper: Double, removedLower: Double, removedUpper: Double,
        ratio: Double
    ) -> (kept: Double, removed: Double) {
        if dz > 0 {
            if keptUpper == .infinity { return (dz, 0) }
            if ratio > 0 ? removedUpper == .infinity : removedLower == -.infinity { return (0, dz / ratio) }
        } else if dz < 0 {
            if keptLower == -.infinity { return (dz, 0) }
            if ratio > 0 ? removedLower == -.infinity : removedUpper == .infinity { return (0, dz / ratio) }
        }
        return (dz, 0)
    }

    /// Maps a primal ray of the reduced problem to the original columns. A removed column
    /// does not move (it was removed with one value), except a slack column of rule P5,
    /// which was removed with its range: it takes the direction that keeps its row's
    /// recession, `slackRay(activity:coefficient:rowLower:rowUpper:)`, with the row's
    /// direction summed over the columns the row had when the rule took the slack (the
    /// steps are walked in reverse, as `expandPrimal` walks them).
    ///
    /// A recession direction of the reduced problem so comes back as one of the problem as
    /// given, with the same objective slope, since a slack has no cost
    /// (`slack_ray_recession` in `SlackColumns.lean`; it needs only that the column is in
    /// no other row, that its entry is not 0 and that its cost is 0). Before the fix cycle
    /// of PRE-10 (defect B) a removed slack was given 0, and `min −x`, `x − s = 0`,
    /// x, s ≥ 0 came back with the direction (1, 0), which breaks the row by 1.
    /// With slack steps: O(n + steps + the stored entries of the slacks' rows).
    ///
    /// A free column singleton of rule P6 moves too: by `−(Σ a_ik·d_k) / a_ij`, the one
    /// direction that keeps the equation it was removed with
    /// (`freeSingletonRay(activity:coefficient:)`; `ray_keeps_row`, `ray_is_forced` in
    /// `FreeColumnSingletons.lean`), in the same walk. The objective slope is that of the
    /// reduced direction (`ray_objective`). This is beyond §7.5, as for P5.
    ///
    /// A column that rule P8 merged gives its direction to the kept column where that one
    /// has no bound on the side it moves to, and otherwise to the removed column, over the
    /// ratio (`mergedColumnRay`), in the same walk; `unboundedColumnRay()` goes through it.
    public func expandPrimalRay(_ ray: [Double]) -> [Double] {
        if isIdentityMapping { return ray }
        var full = [Double](repeating: 0, count: original.n)
        for (k, origin) in columnOrigin.enumerated() { full[Int(origin)] = ray[k] }
        expandRowDefinedRays(&full)
        return full
    }

    /// The ray of the problem as given along the column this presolve recorded as improving
    /// forever (`unboundedColumn`), or `nil` when it recorded none: `unboundedDirection` on
    /// that column, and on every slack column that rule P5 removed the direction
    /// `slackRay(activity:coefficient:rowLower:rowUpper:)` gives it, as in
    /// `expandPrimalRay(_:)` (`slack_ray_good`, `slack_ray_recession` in `SlackColumns.lean`);
    /// 0 elsewhere. The column alone is a ray of what the rules left of its rows; a slack
    /// that was taken out of a row of the column has to follow it where the row as given
    /// has a finite bound on the side the column moves to (`x − s = 0`: s moves with x).
    /// A free column singleton that rule P6 removed with a row of the column moves by
    /// `freeSingletonRay(activity:coefficient:)`, as in `expandPrimalRay(_:)`: a column
    /// that improves forever and stood in a removed equation is a ray of the problem as
    /// given only with the singleton moving beside it (`ray_improves_iff`).
    /// An engine that answers "unbounded" from `unboundedColumn` returns this ray.
    public func unboundedColumnRay() -> [Double]? {
        guard let column = unboundedColumn else { return nil }
        var full = [Double](repeating: 0, count: original.n)
        full[column] = unboundedDirection
        expandRowDefinedRays(&full)
        return full
    }

    /// Restricts a primal vector of the original problem to the reduced columns (§7.6): the
    /// value of a removed column is dropped, that of a column a forcing row fixed (rule P3)
    /// like that of a fixed or an empty one. `expandPrimal` puts the recorded value back, so
    /// a point comes back as it was where its removed columns had the values the presolve
    /// gave them (a slack column of rule P5: the value its row asks of it, which need not be
    /// the one it had where its row leaves a choice; a free column singleton of rule P6: the
    /// value that closes its row, which is the one it had where the point satisfies that
    /// row; a column that a doubleton equation removed, MPR-03.6: the value its equation
    /// gives it from its partner's, which is the one it had where the point satisfies the
    /// equation). O(reduced columns).
    ///
    /// A column that rule P8 merged gets the value of the merged column,
    /// `z = x_j + λ·x_k` (§7.6): the merge steps are taken in the order they were recorded,
    /// each adding `fl(λ·x_k)` to the value of its kept column, before the columns are
    /// dropped. In that order because the removed column of a merge can be the kept column
    /// of an earlier one, whose value is then the merged one already. Every row and the
    /// objective of the reduced problem then read what they read of the point
    /// (`row_through_z`, `cost_through_z` in `DuplicateColumnsMerge.lean`, for an exact
    /// pair with costs in the ratio). The value is not clamped into the merged bounds: a
    /// point outside its bounds comes out as far outside. `expandPrimal` splits z again,
    /// by its own rule: the two columns come back with the same z and not, in general,
    /// with the shares they had. With merge steps: O(n + steps), one copy of the point;
    /// without, as before.
    public func reducePrimal(_ x: [Double]) -> [Double] {
        if isIdentityMapping { return x }
        let hasMerge = steps.contains { step in
            if case .mergedColumn = step { return true }
            return false
        }
        guard hasMerge else { return columnOrigin.map { x[Int($0)] } }
        var full = x
        for step in steps {
            if case .mergedColumn(let kept, let removed, let ratio, _, _, _, _) = step {
                full[kept] += ratio * full[removed]
            }
        }
        return columnOrigin.map { full[Int($0)] }
    }

    /// Maps row duals of the reduced problem (minimization form) to the original rows.
    ///
    /// Removed empty rows get a zero dual, and so do removed redundant rows (rule P2): a row
    /// that cannot bind carries nothing. A row that lost one side to P2 keeps the dual of the
    /// reduced problem, whose sign is that of the side it kept. A removed singleton row gets
    /// the reduced cost of its column when the bound it implied is the one the column rests
    /// on; the steps are undone in reverse, so of several rows that bound the same column the
    /// last and tightest claims the reduced cost and the others see none left. A redundant
    /// row adds 0 to that reduced cost wherever its step sits among the singleton rows.
    /// The row claims only a reduced cost above the rounding of its own sum
    /// (`singletonClaim(column:tightenedLower:tightenedUpper:y:objective:)`): a reduced
    /// cost that is 0 and comes out of the sum as a few units in the last place is nothing
    /// to claim, and over the row's coefficient it would be a dual of any size.
    /// A removed forcing row (rule P3) gets the dual of §7.2: with d⁰_j the reduced cost of
    /// a column it fixed under the duals restored so far, `min(0, min_j d⁰_j / a_ij)` where
    /// the row was forcing at its upper side and `max(0, max_j d⁰_j / a_ij)` at its lower
    /// one. That is the value nearest to 0 that leaves the reduced cost of every such column
    /// on the side of the bound it took, 0 where they all are there already, and never of
    /// the sign the forcing side forbids (`forcingDual(row:atUpper:columns:y:objective:)`;
    /// `PresolveRules+ForcingRows.swift` derives it). "Restored so far" is the rows of the
    /// reduced problem and the rows removed after the forcing row; a singleton row removed
    /// before it is undone after it and finds this dual in the reduced cost of its column.
    /// On the column that attained the forcing row's dual, and on every column that tied
    /// it, that reduced cost is 0 by construction and a few units in the last place as
    /// computed (`a·(d⁰/a)` need not be `d⁰`). It is below the rounding of its sum, so the
    /// singleton row claims nothing there: the one rule of the paragraph above, with no
    /// record of which column attained what.
    ///
    /// A dominated column (rule P4) adds nothing: the duals of the reduced problem leave its
    /// reduced cost on the side of the bound it took (d_j ≥ c_j ≥ 0 at a lower bound,
    /// d_j ≤ c_j ≤ 0 at an upper one; `PresolveRules+DominatedColumns.swift` has the proof
    /// and what it asks of a row without bounds). Where that bound was made by a singleton
    /// row, the row takes the reduced cost like that of any column on its bound.
    ///
    /// A slack column (rule P5) adds nothing either, and its row keeps its dual: the widened
    /// row has the same dual as the row (`slack_postsolve_kkt`, `slack_postsolve_optimal`),
    /// and the slack's reduced cost is then `d_j = −a_ij·y_i`, of the sign of the bound of
    /// x_j that supplied the side the row sits on. In exact arithmetic `expandPrimal` puts
    /// x_j on that bound whenever `y_i ≠ 0` (`wLo_hit`, `wHi_hit`). In doubles the two
    /// functions do not see each other: `expandPrimal` reads the point alone, and where the
    /// row's activity is a rounding inside its widened bound, in an equation, x_j is the
    /// supplying bound less that rounding over a_ij, so the pair misses complementarity by
    /// `|d_j|` times that distance: rounding times a dual (`PresolveRules+SlackColumns.swift`
    /// has what was measured).
    ///
    /// A free column singleton (rule P6) gives the equation it left with the dual
    /// `c_j / a_ij`, from the cost and the entry its step carries (the working cost when
    /// the rule fired, which an earlier firing may have changed): its own reduced cost is
    /// then 0 and the reduced cost of every other column of the row is the reduced
    /// problem's cost (`own_reduced_cost_zero`, `reduced_costs_agree`,
    /// `dual_objective_agrees` in `FreeColumnSingletons.lean`). These duals are written
    /// before the walk, because the singleton rows and forcing rows undone in it read
    /// reduced costs from the costs of the problem as given
    /// (`writeFreeSingletonDuals(into:)`). In a dual ray the row gets 0: the singleton is
    /// free, and its only entry must carry nothing.
    ///
    /// A row that rule P7 merged into another (a duplicate row) gets the merged row's dual
    /// over the ratio of the two rows where the end that dual leans on, the lower one for
    /// y > 0 and the upper one for y < 0, was the removed row's, and the kept row then
    /// gets 0; otherwise the kept row keeps the dual and the removed row gets 0
    /// (`duplicateDualGoesToRemoved(_:lowerFromRemoved:upperFromRemoved:)`). The reduced
    /// cost of every column is the same either way for an exact pair, so the steps
    /// undone later read what they would have read. Several rows merged into one are
    /// undone last first: a later merge that supplied the end takes the dual, and the
    /// earlier ones then see 0.
    ///
    /// A doubleton equation (v0.2 §7.8) gets the dual that makes the reduced cost of the
    /// column it removed 0, `y_i = (c_j − Σ_{r≠i} a_rj·y_r) / a_j` with the cost and the
    /// entries its step recorded (the working ones when the rule fired): the reduced cost
    /// of the kept column is then its reduced cost in the reduced problem, and no other
    /// reduced cost moves (`Y1_identity`, `Y2_xj_basic` in `DoubletonDuals.lean`).
    /// Where that reduced cost leans on an end of the kept column's box that a bound of
    /// the removed column gave it (the lower end for a positive one, the upper end for a
    /// negative one), the equation gets `y_i = (c_k − Σ_{r≠i} a_rk·y_r) / a_k` instead:
    /// the kept column then has the reduced cost 0 and the removed one `−d'_k / q`, of the
    /// sign of its bound that supplied the end (`Y3_transferred`, `Y3_four_cases`;
    /// `settleDoubletonDual(row:kept:record:y:waiting:objective:)` has the rule, and what
    /// "= 0" is). This function has no statuses: it reads the end off the sign.
    /// That dual is on the equation from before the walk and is computed again whenever a
    /// dual it reads is written, because the steps undone in the walk read reduced costs
    /// from the costs and the columns of the problem as given
    /// (`PendingDoubletons` in `PresolveRules+Doubleton.swift`). In a dual ray the same
    /// without the cost. Mode `.reduceMILP` owes no duals (`hasDualPostsolve`); the
    /// function does there what it does anywhere.
    ///
    /// Duals that are not finite stay visible on the row that has them: a NaN among the
    /// duals read for a forcing row makes that row's dual NaN, and an infinite ratio on
    /// the binding side makes it infinite (`forcingDual`). A singleton row claims nothing
    /// from a reduced cost that is not a number or that is infinite (the rounding of such
    /// a sum is infinite too): its own entry stays 0.
    ///
    /// With `objective: false` the same reconstruction is applied to a dual ray, whose
    /// "reduced cost" is `−Aᵀy`: the ray's use of a tightened column bound is handed back to
    /// the row that created that bound. A removed redundant row gets 0 in a ray too, and the
    /// ray of a row that lost a side uses the side it kept: both are bounds of the original
    /// problem. A forcing row gets the entry of its formula with the costs left out: the
    /// ray of the reduced problem leans, through the row bounds the fixed values went into,
    /// on the bound each column took, and that entry keeps every such column leaning there;
    /// with 0 the ray could lean on a column's other bound, which need not exist. (§7.5
    /// does not require the rules beyond v0.1 to map rays.)
    ///
    /// O(rows + steps), plus for each singleton-row step the stored entries of its column
    /// and for each forcing-row step those of the columns it fixed. One array of
    /// `original.m` duals; nothing else is allocated unless the presolve substituted a
    /// doubleton equation. Then: the recorded entries of the removed columns once, and
    /// for each dual written in the walk the doubleton steps that read it, each once per
    /// write (`PendingDoubletons.wrote(row:_:)`).
    public func expandDual(_ y: [Double], objective: Bool = true) -> [Double] {
        if isIdentityMapping { return y }
        var full = [Double](repeating: 0, count: original.m)
        for (k, origin) in rowOrigin.enumerated() { full[Int(origin)] = y[k] }
        // Rule P6, before the walk: the dual of every equation that left with a free
        // column singleton. A ray gets 0 there, the 0 the vector starts with.
        if objective { writeFreeSingletonDuals(into: &full) }
        // Doubleton equations (MPR-04.1), before the walk and during it: the dual of every
        // equation the rule removed, by the first formula, kept right while its step waits.
        var doubletons = PendingDoubletons(steps: steps, objective: objective)
        doubletons.start(&full)
        for index in steps.indices.reversed() {
            let step = steps[index]
            // Specification v0.2 §13.1 (defense D1, step DEF-01.5): the fault hook, `nil`
            // unless a test set it. The dual this step restored is negated as the step is
            // left, so the steps undone after it read it negated.
            defer {
                if objective, postsolveFault == .flipDual(step: index), let row = Self.restoredDualRow(of: step),
                   full[row] != 0 {
                    full[row] = -full[row]
                    doubletons.wrote(row: row, &full)
                }
            }
            switch step {
            case .fixedColumn, .emptyColumn, .emptyRow, .relaxedRowSide, .dominatedColumn:
                // No dual to restore: a removed column has none, an empty row keeps the 0 it
                // starts with, and a row that lost a side is a row of the reduced problem.
                continue
            case .mergedColumn:
                // Rule P8, the merge: no row changed, so no dual moves. With the duals as
                // they are the removed column's reduced cost is the ratio times the kept
                // one's for an exact pair with costs in the ratio (`rc_identity`,
                // `rc_exact_of_defs` in `DuplicateColumnsMerge.lean`).
                continue
            case .doubleton(let row, _, let kept, let record):
                // Doubleton equations (MPR-04.1): the equation has the first formula's
                // dual already, under the duals as they are now (`PendingDoubletons`).
                // The removed column's reduced cost is 0 with it and the kept column's is
                // the reduced problem's (`Y2_xj_basic`). From here on it is a dual
                // like any other: the steps recorded before this one read it as it is.
                doubletons.leave()
                // MPR-04.2: where that reduced cost leans on an end the removed column
                // supplied, the second formula.
                _ = settleDoubletonDual(
                    row: row, kept: kept, record: record, y: &full, waiting: &doubletons, objective: objective)
            case .freeColumnSingleton:
                // Rule P6: the row's dual was written before the walk
                // (`writeFreeSingletonDuals(into:)` says why there), and no other dual
                // moves (`reduced_costs_agree` in `FreeColumnSingletons.lean`).
                continue
            case .slackColumn:
                // Rule P5: the dual of the slack's row is unchanged and no other dual moves
                // (`slack_postsolve_kkt` in `SlackColumns.lean`). A dual ray keeps its
                // multipliers too: one that reads a finite widened bound reads a finite bound
                // of the row and of the slack with the same value (`slack_farkas_pos`,
                // `slack_farkas_neg`). The row's entry is the
                // reduced problem's, or what the step that removed the widened row later
                // gave it (0 for a row left without bounds, `free_widened_dual_zero`): that
                // step was undone before this one. For a dual point and for a ray.
                continue
            case .redundantRow(let row):
                // y_i = 0, for a dual point and for a ray. It is the 0 the vector starts with
                // (the row is not in the reduced problem and no other step writes its entry).
                full[row] = 0
            case .duplicateRow(let kept, let removed, let ratio, let lowerFromRemoved, let upperFromRemoved):
                // Rule P7: the dual of the merged row goes to the row that supplied the end
                // it leans on (`duplicateDualGoesToRemoved` has the rule and the proofs).
                // `full[kept]` is the merged row's dual here: the reduced problem's, or
                // what a step recorded after the merge and undone before it left there (a
                // later merge into the same row that took the dual leaves 0). For a dual
                // point and for a ray.
                let merged = full[kept]
                if Self.duplicateDualGoesToRemoved(
                    merged, lowerFromRemoved: lowerFromRemoved, upperFromRemoved: upperFromRemoved)
                {
                    full[removed] = merged / ratio
                    full[kept] = 0
                } else {
                    full[removed] = 0
                }
                doubletons.wrote(row: removed, &full)
                doubletons.wrote(row: kept, &full)
            case .forcingRow(let row, let atUpper, let columns):
                // The dual of §7.2 P3, from the reduced costs of the forced columns under the
                // duals restored so far: those of the kept rows and of the rows removed after
                // this one. It is written here, before the earlier steps are undone, so that
                // a singleton row that made a bound of a forced column finds it in that
                // column's reduced cost. A ray (`objective` false) takes the same path
                // without the costs.
                full[row] = forcingDual(
                    row: row, atUpper: atUpper, columns: columns, y: full, objective: objective
                ).dual
                doubletons.wrote(row: row, &full)
            case .singletonRow(let row, let column, let coefficient, let tightenedLower, let tightenedUpper):
                // The row takes the reduced cost of its column where the bound it made is the
                // one the column rests on, and only a reduced cost that is more than the
                // rounding of its sum: a column that attained or tied a forcing row's dual
                // has 0 there by construction and rounding as computed.
                let claim = singletonClaim(
                    column: column, tightenedLower: tightenedLower, tightenedUpper: tightenedUpper,
                    y: full, objective: objective)
                if claim.lower || claim.upper {
                    full[row] = claim.reducedCost / coefficient
                    doubletons.wrote(row: row, &full)
                }
            }
        }
        return full
    }

    /// Whether the dual `y` of a merged row (rule P7) belongs to the removed row of the
    /// pair: the end it leans on, the lower one for y > 0 and the upper one for y < 0 (the
    /// sign convention of the minimization form, as for every row), is the removed row's.
    /// Then `y_removed = y / ratio` and `y_kept = 0`; otherwise `y_kept = y` and
    /// `y_removed = 0`. `expandDual` applies it, to a dual point and to a dual ray alike.
    ///
    /// What is proved (`DuplicateRowsMerge.lean`, over the rationals): the dual objective
    /// keeps its term, `y·(B/λ) = (y/λ)·B` for the bound B of the removed row that made
    /// the end (`dual_objective`); `y/λ` has the sign the removed row's bound asks for,
    /// the same sign for λ > 0 and the other for λ < 0, where its other bound made the end
    /// (`dual_sign_pos_pos`, `dual_sign_pos_neg`, `dual_sign_neg_pos`, `dual_sign_neg_neg`);
    /// a merged row on that end has the removed row on its bound (`complementarity`); and
    /// the reduced cost of column j moves by `(y/λ)·r_j` with `r_j = λ·a_ij − a_kj`
    /// (`dual_reduced_cost`): by nothing for an exact pair, by at most 4 rounding units of
    /// `|y_removed·a_kj|` for a rounded multiple, and by up to 1e-10 of it for a near
    /// multiple inside its box. Measured in doubles (`exact-merge.py` part 5): the
    /// rounding of `y/λ` adds at most 0.89 units of `|y·a_ij|`.
    ///
    /// A dual of 0 leans on nothing and stays (the removed row gets 0). A NaN compares
    /// false both ways and stays on the kept row, where it is visible; an infinite dual
    /// moves like any other and stays infinite.
    static func duplicateDualGoesToRemoved(_ y: Double, lowerFromRemoved: Bool, upperFromRemoved: Bool) -> Bool {
        (y > 0 && lowerFromRemoved) || (y < 0 && upperFromRemoved)
    }

    /// Writes the dual of every equation that rule P6 removed with a free column singleton
    /// into `full` (one entry per original row): `y_i = c_j / a_ij`, with the cost and the
    /// entry of the step. The cost is the working cost the column had when the rule fired:
    /// the cost of the problem as given unless an earlier firing changed it, and then the
    /// dual that pays the column in full all the same (in a chain of two, the second
    /// column's reduced cost is its cost less the first row's dual times its entry there,
    /// which is that working cost). The quotient is the double the reduction took, so it
    /// is finite.
    ///
    /// With that dual the singleton's reduced cost is 0 (`own_reduced_cost_zero`), the
    /// reduced cost of every other column of the row is its cost in the reduced problem
    /// (`reduced_costs_agree`), and the two dual objectives agree (`dual_objective_agrees`).
    /// No other dual moves.
    ///
    /// Where it is written: before the reverse walk over the steps, not at the step's place
    /// in it. The dual depends on the step alone, and it must be there for every step that
    /// reads a reduced cost from the costs of the problem as given
    /// (`singletonClaim`, `forcingDual`): a step recorded before the firing reads a problem
    /// that still has the row, and a step recorded after it reads a problem in which the
    /// costs of the row's other columns are `c_k − a_ik·y_i`, which is the cost as given
    /// less this row's term. A step recorded after the firing is undone before it, and
    /// would find 0 here if the dual were written in the walk.
    private func writeFreeSingletonDuals(into full: inout [Double]) {
        for step in steps {
            if case .freeColumnSingleton(_, let row, let coefficient, let cost, _) = step {
                full[row] = cost / coefficient
            }
        }
    }

    /// The reduced cost of the original column `column` under the duals `y` (one entry per
    /// original row), and whether the singleton row that tightened its lower or its upper
    /// bound claims it for its dual (`expandDual`, and the basis expansion with duals: the
    /// one rule of both, so that the dual and the basis never disagree).
    ///
    /// The reduced cost is `c_j − Σ_k a_kj·y_k`, the terms subtracted in the order of the
    /// stored column (`−Σ_k a_kj·y_k` with `objective: false`, for a ray). The row claims it
    ///
    ///     lower:  the row tightened the lower bound and the reduced cost is > 0
    ///     upper:  the row tightened the upper bound and the reduced cost is < 0
    ///
    /// and in either case only when it is above the rounding of its own sum,
    ///
    ///     |reduced cost|  >  (n + 1) × ulp(1) × (|c_j| + Σ_k |a_kj·y_k|)
    ///
    /// with n the number of stored entries of the column (c_j left out for a ray, as in
    /// the sum). Write M for that magnitude and u for ½ ulp(1); the threshold is
    /// (2n + 2)·u·M. Why that much, to first order in u:
    ///
    /// - the sum has n + 1 terms, n of them products that round by u each, taken off in n
    ///   subtractions that round by u of a partial sum each: the computed value is within
    ///   (n + 1)·u·M of the exact sum of the same terms;
    /// - the case the rule is there for is the column that attains a forcing row's dual,
    ///   or whose ratio equals it (`forcingDual`). Its reduced cost is 0 by construction
    ///   and not in the numbers: the dual y_i is the quotient fl(d⁰_j / a_ij) of a d⁰_j
    ///   that is itself a rounded sum of n terms. With M_r the magnitude of those terms
    ///   and M_i = |a_ij·y_i| (M = M_r + M_i), the exact sum is off 0 by up to n·u·M_r for
    ///   d⁰_j and u·M_i for the quotient, and the computed one by (n + 1)·u·M more:
    ///   (2n + 1)·u·M at most.
    ///
    /// So the factor 2 over the first bound is not spare. The forcing case takes 2n + 1
    /// parts of the 2n + 2, and the one part left, u·M, is what the second-order terms and
    /// the rounding of the magnitude itself (it is summed in doubles) have to fit in:
    /// they are of the order of n²·u²·M, far below u·M while n² is far below 2⁵³.
    ///
    /// A value at or below the threshold can therefore be the rounding of an exact 0, and
    /// the row's dual would be that value over the row's coefficient: `−1 + 49·fl(1/49)` is
    /// −1.1e-16, and over a coefficient of 1e-10 a dual of −1.1e-6 on a row that may have
    /// slack. Besides the forcing case, any column has such a 0 whose cost its other rows
    /// pay exactly.
    ///
    /// What the rule does not take away: a reduced cost that is the cost alone (every dual
    /// in the column's rows is 0) is claimed however small it is; its threshold is
    /// (n + 1) × 2.2e-16 × |c_j|, far below |c_j|. What it does: a reduced cost at or below
    /// the threshold is not claimed, rounding or not, and the rule cannot tell which. With
    /// c_j = 1 and one entry whose a·y is 1 − 2⁻⁵² the reduced cost is 2⁻⁵², exactly, the
    /// threshold is 8.9e-16, and nothing is claimed. The pair returned then has that much,
    /// at most a relative (n + 1) × 2.2e-16 of the column's terms, left on the column: the
    /// size of the rounding the pair has in any case.
    ///
    /// No claim for a reduced cost that is NaN (every comparison is false) or infinite (the
    /// magnitude is infinite then, and nothing is above it): a dual that is not finite stays
    /// on the row that has it and is not handed on.
    ///
    /// No named tolerance: the threshold is the rounding of the arithmetic done here,
    /// `Double.ulpOfOne` and the number of operations, and nothing of the model's units.
    ///
    /// O(stored entries of the column); no allocation.
    ///
    /// - Precondition: `y.count == original.m`, and `column` is a column of the original
    ///   problem.
    func singletonClaim(
        column: Int, tightenedLower: Bool, tightenedUpper: Bool, y: [Double], objective: Bool = true
    ) -> (reducedCost: Double, lower: Bool, upper: Bool) {
        precondition(y.count == original.m, "the duals are those of the original rows")
        precondition(column >= 0 && column < original.n, "not a column of the original problem")
        let a = original.a
        var reducedCost = objective ? original.c[column] : 0
        var magnitude = Swift.abs(reducedCost)
        for p in a.colStart[column]..<a.colStart[column + 1] {
            let term = a.values[p] * y[Int(a.rowIndex[p])]
            reducedCost -= term
            magnitude += Swift.abs(term)
        }
        let entries = a.colStart[column + 1] - a.colStart[column]
        let rounding = Double(entries + 1) * Double.ulpOfOne * magnitude
        let claimable = Swift.abs(reducedCost) > rounding
        return (
            reducedCost,
            claimable && tightenedLower && reducedCost > 0,
            claimable && tightenedUpper && reducedCost < 0
        )
    }

    /// Maps a basis of the reduced problem to a basis of the original one, from the statuses
    /// alone.
    ///
    /// A column that a removed singleton row fixed onto one of the column's own bounds can rest
    /// on that bound or on the row; only the sign of its reduced cost tells. This form assumes
    /// the row, so the result is a basis of the right vertex that need not be dual feasible.
    /// With the duals at hand use `expandBasis(_:duals:)`.
    ///
    /// The logical of a row removed as redundant (rule P2) is basic: one basic column more for
    /// one row more, so the count stays right. The logical of a row that lost a side keeps
    /// its status, and is `.fixed` where it is nonbasic and the original row is an equation.
    ///
    /// A column that a forcing row fixed (rule P3) is nonbasic at the bound it took, `.atLower`
    /// or `.atUpper`, never `.fixed`: the original problem does not fix it. The logical of the
    /// forcing row is basic, which keeps the count (whether the row binds is in its dual,
    /// which this form does not have: see `expandBasis(_:duals:)`). Where the bound the
    /// column took was created by a singleton row removed before, that row's step then makes
    /// the column basic and its own logical nonbasic, as for a column of the reduced basis.
    ///
    /// A dominated column (rule P4) is nonbasic at the bound it took, `.atLower` or
    /// `.atUpper`, and `.fixed` where the original problem gives it one value (equal
    /// bounds: the status every nonbasic column with equal bounds has, `Basis.nonbasicStatus`;
    /// it can only be met with rule 1 off). No logical changes for it. A bound that a
    /// singleton row made is treated as for a forced column: the column becomes basic.
    ///
    /// So a forcing row changes nothing in what this form returns (PRE-08.4): `original.m`
    /// basic columns, a basis whenever the reduced one is (the row brings its own logical),
    /// with every forced column that is nonbasic on the value `expandPrimal` gives it.
    /// Where the row binds, that is a hint and no more: the logical is basic and its
    /// reduced cost, the row's dual, is not 0. The engine that takes the basis as a start
    /// repairs it in its own iterations, as it repairs any hint (§7.6).
    ///
    /// A free column singleton (rule P6) comes back `.basic`, and the logical of the equation
    /// it left with nonbasic and `.fixed`: one basic column more for one row more, and a
    /// basis whenever the reduced one is, because the singleton's one entry is not 0
    /// (`expanded_basis_injective`, `expanded_basis_surjective` in
    /// `FreeColumnSingletons.lean`). All four forms of `expandBasis` give the same for it.
    ///
    /// A slack column (rule P5) comes back by the three cases of §7.2, read off the status
    /// of its row's logical when its step is undone (the reduced logical, or what the step
    /// that removed the widened row later made of it: basic for a row P2 removed):
    ///
    /// - (α) the logical nonbasic at a finite widened bound: the slack is nonbasic at the
    ///   bound that supplied it and the logical nonbasic at the matching bound of the row
    ///   (`.fixed` where the row was an equation when the rule ran);
    /// - (β) the logical basic and a bound of the slack keeps the row: the slack nonbasic
    ///   there, the logical still basic;
    /// - (γ) the logical basic and no bound keeps the row: the slack basic and the logical
    ///   nonbasic at the bound the row then sits on.
    ///
    /// The number of basic columns is that of the reduced basis in each case, and (γ)
    /// exchanges the logical for a column that is a multiple of it (`gamma_count`,
    /// `gamma_exchange_nonsingular`, `alpha_beta_same_columns` in `SlackColumns.lean`). A
    /// slack whose working bounds are equal is `.fixed`. Which of (β) and (γ) holds, and at
    /// which bound, depends on the row's activity, which the statuses do not hold:
    /// `expandBasis(_:primal:)` and `expandBasis(_:duals:primal:)` take the point and decide
    /// as `expandPrimal` does, so that statuses and values agree. This form and
    /// `expandBasis(_:duals:)` have no point and decide by the bounds alone: (γ) where the
    /// row was an equation when the rule ran (no bound of a slack that is not fixed keeps an
    /// equation unless the row sits on a widened bound) and where the slack has no finite
    /// bound; otherwise (β) at the slack's lower bound if it is finite, else at its upper
    /// one. That is exact for an equation, for a fixed and for a free slack. For a slack in
    /// a row that is not an equation it is a hint and no more: the bound it names need not
    /// be the one the slack's value is on, and the basis is then not the basis of the point
    /// `expandPrimal` returns. A hint is for starting an engine, which repairs it. An engine
    /// that returns a basis beside a point passes the point, `expandBasis(_:primal:)` or
    /// `expandBasis(_:duals:primal:)`, as the simplex does (fix cycle of PRE-10, defect C).
    /// A logical that is nonbasic and
    /// names no finite bound of the widened row (`.free`, or a hint) is handed through with
    /// the slack nonbasic.
    ///
    /// A duplicate row (rule P7): where the merged row's logical is nonbasic at an end
    /// that the removed row supplied, the removed row's logical is nonbasic at the bound
    /// that made the end (its lower bound for the lower end and a positive ratio, its
    /// other bound for a negative one; `.fixed` for an equation of the original problem)
    /// and the kept row's logical is basic. Otherwise the removed row's logical is basic
    /// and the kept row's keeps its status. A `.fixed` logical of a merged equation does
    /// not say the end: the sign of the dual does where duals are given
    /// (`expandBasis(_:duals:)`), and with a dual of 0 or without duals an end of the
    /// kept row is taken where there is one. One basic column more for the row either
    /// way; that the result is a basis where the reduced one is, is tested (factored),
    /// not proved.
    ///
    /// A merged column (rule P8), with the status of z (the kept column in the reduced
    /// basis, or what the undoing of later steps gave it) and `z = x_j + λ·x_k`:
    ///
    /// - z basic, with a point (`expandBasis(_:primal:)`, `expandBasis(_:duals:primal:)`):
    ///   the split of `expandPrimal` decides. Where x_k stays on its bound (its bound
    ///   nearest zero, or the bound that composes an end of the range z is at) x_k is
    ///   nonbasic there (`.atLower`, `.atUpper`; `.fixed` where its bounds are equal;
    ///   `.free` at 0 without bounds) and x_j is basic; where x_j took the bound it left
    ///   through, x_j is nonbasic there and x_k is basic.
    /// - z nonbasic at an end of its range (`.atLower`, `.atUpper`, `.fixed`): both
    ///   nonbasic at the bounds that compose the end (for λ < 0, x_k on the opposite
    ///   side), `.fixed` where a column's own bounds are equal.
    /// - z `.free` (or a status that names no end the range has): both nonbasic where the
    ///   split of 0 puts them; the rule merges into a column without bounds only where
    ///   that is a bound of each, or 0 for a column without bounds.
    /// - Without a point a basic z gives x_j basic and x_k nonbasic at its bound nearest
    ///   zero: a hint, as for a slack, which need not be the basis of the point
    ///   `expandPrimal` returns.
    ///
    /// One of the two is basic exactly when z is, so the count is the reduced basis's.
    /// For an exact pair the basic column of the two spans what z's column spans, so the
    /// result is a basis where the reduced one is (an argument; the tests factor it, no
    /// Lean). No dual is touched and no reduced cost is written: with the duals
    /// `expandDual` returns, `d_k = λ·d_j` (`rc_exact_of_defs`, `rc_exact_pos`,
    /// `rc_exact_neg`, `rc_exact_zero` in `DuplicateColumnsMerge.lean`), so the two
    /// reduced costs have the signs the composing bounds ask for.
    ///
    /// A doubleton equation (v0.2 §7.8) comes back with its logical nonbasic, `.fixed`,
    /// and one of its two columns basic for it. Which, by the end of its box after the
    /// step that the kept column x_k rests on (`doubletonEnd`):
    ///
    /// - x_k basic or free in the basis so far: the removed column x_j is basic and x_k
    ///   keeps its status;
    /// - x_k on an end that is a bound of its own: x_j is basic and x_k nonbasic on that
    ///   bound, `.atLower` or `.atUpper` by its bounds before the step (`.fixed` only
    ///   where those are equal), not the status it came with;
    /// - x_k on an end that a bound of x_j gave it: x_k is basic and x_j nonbasic on that
    ///   bound (for q > 0 its upper bound gives the lower end, for q < 0 its lower one).
    ///
    /// Where the two ends differ the status of x_k names the end. Where they are one value
    /// (the fixed case) it does not, and this form has no reduced cost to ask: it takes an
    /// end that is x_k's own where there is one (x_j basic), the lower end otherwise. So
    /// the result has `original.m` basic columns and is a basis whenever the reduced one
    /// is (`Y6_count`, `Y6_nonsingular` in `DoubletonDuals.lean`: neither entry of the
    /// equation is 0), with every nonbasic column of the pair on the value `expandPrimal`
    /// gives it. Outside the fixed case it is the basis `expandBasis(_:duals:)` returns
    /// (`Y7_duals_only_matter_when_fixed`). In the fixed case it is a basis of the point
    /// that need not be optimal where the reduced one is (`Y7_fixed_case_undecided`): no
    /// start without iterations is promised there. (Row MPR-04.3 had "without duals: x_j
    /// basic" in every case; that names a basic solution outside the bounds of x_j where
    /// x_k is on a transferred end: `Y7_always_xj_basic_refuted`.)
    ///
    /// A row without bounds that holds x_j and whose logical is nonbasic, `.free`, in the
    /// reduced basis keeps that status, and it is then not the status of the point: the
    /// row's activity in the problem as given is `a_rj·p` more than in the reduced problem
    /// (`Y5_free_row_refuted`); its dual 0 stays right. Rule P2 removes such rows before
    /// an engine sees them; under rules without `.redundantRows` the status is a hint.
    ///
    /// `reduceBasis` is the inverse: where x_k came back basic for a transferred end it
    /// gets that end again, so an expanded basis reduces to the basis it came from, but for
    /// a `.fixed` or `.free` that the step itself had changed.
    public func expandBasis(_ basis: Basis) -> Basis {
        expandedBasis(basis, duals: nil, primal: nil)
    }

    /// As `expandBasis(_:)`, with the point `x` of the reduced problem that the basis
    /// belongs to: a slack column (rule P5) then gets the status of the value `expandPrimal(x)`
    /// gives it. A point of the wrong length is ignored.
    public func expandBasis(_ basis: Basis, primal x: [Double]) -> Basis {
        expandedBasis(basis, duals: nil, primal: x.count == reduced.n ? x : nil)
    }

    /// As `expandBasis(_:duals:)`, with the point `x` of the reduced problem as well: a slack
    /// column (rule P5) then gets the status of the value `expandPrimal(x)` gives it. Duals
    /// or a point of the wrong length are ignored.
    public func expandBasis(_ basis: Basis, duals y: [Double], primal x: [Double]) -> Basis {
        expandedBasis(basis, duals: y.count == reduced.m ? y : nil, primal: x.count == reduced.n ? x : nil)
    }

    /// Maps an optimal basis of the reduced problem to an optimal basis of the original one.
    ///
    /// `y` holds the row duals of the reduced problem in minimization form, as for
    /// `expandDual(_:objective:)`. The duals of the removed singleton rows are rebuilt as
    /// `expandDual` rebuilds them, and a fixed column is made basic only when the row that fixed
    /// it claims its reduced cost; otherwise the column stays nonbasic on its own bound and the
    /// row's logical is basic.
    ///
    /// A removed forcing row (rule P3) gets its dual as in `expandDual`, from
    /// `forcingDual(row:atUpper:columns:y:objective:)` on the same vector. Where that dual
    /// is finite and not 0 the row binds: the forced column that attains the dual (of equal
    /// ratios the lowest index) becomes `.basic`, with the reduced cost 0, and the row's
    /// logical is nonbasic at the forced bound, `.atUpper` for a row forcing at its upper
    /// side and `.atLower` at its lower one, `.fixed` where the original row is an
    /// equation. Where the dual is 0 the logical is basic and every forced column is
    /// nonbasic on the bound it took. A singleton row of the attaining column that is
    /// undone later leaves the column basic and keeps its own logical basic.
    ///
    /// A forcing dual that is not finite exchanges nothing, and the logical stays basic:
    /// for a NaN no column attains it; for ±∞ the column that does is not taken, because
    /// the dual is not representable (a ratio that overflowed, or the echo of a dual that
    /// was infinite already), and a basis cannot be said to be optimal for it. `expandDual`
    /// shows the value.
    ///
    /// A doubleton equation (v0.2 §7.8) gets its dual as in `expandDual`, by the same
    /// function, and the statuses `expandBasis(_:)` describes. In the
    /// fixed case (the box of the kept column after the step is one value, or its status
    /// is `.fixed`) the end is the one its reduced cost leans on, the lower end for a
    /// positive one and the upper end for a negative one, above the rounding of its own
    /// sum (`doubletonLean`); for a reduced cost of 0 an end that is the kept column's
    /// own. With an optimal basis and optimal duals of the reduced problem the expanded
    /// basis is optimal, ties included (`Y8_optimal_basis` in `DoubletonDuals.lean`, in
    /// exact arithmetic). In doubles the status and the sign can disagree by what the
    /// reduced pair is off: a kept column on a transferred end whose reduced cost has the
    /// other sign by δ comes back basic with that δ. Where the other end is transferred too,
    /// the removed column gets `δ / |q|` of the wrong sign only where that is no more than δ
    /// or δ is above the dual tolerance (`settleDoubletonDual`).
    ///
    /// The basis therefore agrees with `expandDual(y)`, and has `original.m` basic columns.
    /// Duals of the wrong length are ignored (the result is that of `expandBasis(_:)`).
    ///
    /// This form has no point. For a slack column (rule P5) in a row that is not an
    /// equation it names a bound by the bounds alone, as `expandBasis(_:)` says: a hint,
    /// not the basis of the point `expandPrimal` returns. An engine passes the point:
    /// `expandBasis(_:duals:primal:)`.
    public func expandBasis(_ basis: Basis, duals y: [Double]) -> Basis {
        expandedBasis(basis, duals: y.count == reduced.m ? y : nil, primal: nil)
    }

    private func expandedBasis(_ basis: Basis, duals y: [Double]?, primal x: [Double]?) -> Basis {
        if isIdentityMapping { return basis }
        let n = original.n
        let m = original.m
        let reducedN = reduced.n
        // The values `expandPrimal` gives, where the caller has the point: read for the
        // slack columns of rule P5, and with them the branch of every split of a merged
        // column (rule P8), in the order the merge steps are undone below.
        var branches: [MergedSplit] = []
        var point: [Double]? = nil
        if let x {
            var values = removedValue
            for (k, origin) in columnOrigin.enumerated() { values[Int(origin)] = x[k] }
            expandRowDefinedValues(&values, branch: { branches.append($0) })
            point = values
        }
        var nextBranch = 0
        // Row duals of the original problem, rebuilt step by step as `expandDual` does. Used
        // only when `y` is given.
        var full = [Double](repeating: 0, count: m)
        if let y {
            for (k, origin) in rowOrigin.enumerated() { full[Int(origin)] = y[k] }
            // Rule P6, before the walk, as in `expandDual`: the claims of the singleton rows
            // and the forcing duals below read reduced costs that these duals are part of.
            writeFreeSingletonDuals(into: &full)
        }
        // Doubleton equations (MPR-04.1), as in `expandDual` and only with duals: the
        // first formula's dual of every equation the rule removed, kept right in the walk.
        var doubletons = PendingDoubletons(steps: y == nil ? [] : steps, objective: true)
        doubletons.start(&full)
        var status = [BasisStatus](repeating: .basic, count: n + m)
        var placed = [Bool](repeating: false, count: n + m)
        for (k, origin) in columnOrigin.enumerated() {
            status[Int(origin)] = basis.status[k]
            placed[Int(origin)] = true
        }
        for (k, origin) in rowOrigin.enumerated() {
            status[n + Int(origin)] = basis.status[reducedN + k]
            placed[n + Int(origin)] = true
        }
        for step in steps.reversed() {
            switch step {
            case .fixedColumn(let column, _):
                status[column] = .fixed
            case .emptyColumn(let column, _, let columnStatus):
                status[column] = columnStatus
            case .dominatedColumn(let column, _, let atUpper):
                // Nonbasic at the bound it took (rule P4), `.fixed` where the original
                // problem gives the column one value. Its reduced cost has the sign of that
                // bound under any duals of the right signs (`postsolve_nothing_to_repair`,
                // `postsolve_nothing_to_repair_up` in `DominatedColumns.lean`): no dual is
                // touched and no logical changes. Where the bound was made by a singleton
                // row removed before, that row's step, undone after this one, makes the
                // column basic and its own logical nonbasic, as for a forced column.
                if original.xl[column] == original.xu[column] {
                    status[column] = .fixed
                } else {
                    status[column] = atUpper ? .atUpper : .atLower
                }
            case .mergedColumn(
                let kept, let removed, let ratio, let keptLower, let keptUpper, let removedLower, let removedUpper):
                // Rule P8, the merge (the doc comment of `expandBasis(_:)` has the cases).
                // `status[kept]` is the merged column's: the reduced one, or what the steps
                // recorded later and undone before made of it.
                var branch: MergedSplit? = nil
                if point != nil, nextBranch < branches.count {
                    branch = branches[nextBranch]
                    nextBranch += 1
                }
                let range = PresolveWorkspace.mergedBounds(
                    keptLower: keptLower, keptUpper: keptUpper, removedLower: removedLower,
                    removedUpper: removedUpper, ratio: ratio)
                // Nonbasic at the bounds that compose an end; `.fixed` for one value.
                let keptFixed = keptLower == keptUpper
                let removedFixed = removedLower == removedUpper
                let keptAtLower: BasisStatus = keptFixed ? .fixed : .atLower
                let keptAtUpper: BasisStatus = keptFixed ? .fixed : .atUpper
                let removedAtLowerEnd: BasisStatus = removedFixed ? .fixed : (ratio > 0 ? .atLower : .atUpper)
                let removedAtUpperEnd: BasisStatus = removedFixed ? .fixed : (ratio > 0 ? .atUpper : .atLower)
                if status[kept] == .basic {
                    // One of the two is basic: the split says which.
                    switch branch {
                    case .lowerEnd?: status[removed] = removedAtLowerEnd
                    case .upperEnd?: status[removed] = removedAtUpperEnd
                    case .keptAtLower?:
                        status[kept] = keptAtLower
                        status[removed] = .basic
                    case .keptAtUpper?:
                        status[kept] = keptAtUpper
                        status[removed] = .basic
                    case .removedAtItsBound?, .notANumber?, nil:
                        // On its bound nearest zero; without a point, a hint.
                        status[removed] = Basis.nonbasicStatus(lower: removedLower, upper: removedUpper)
                    }
                } else {
                    // Both nonbasic. The end of the merged range that the status names.
                    var atLowerEnd: Bool? = nil
                    if let range {
                        switch status[kept] {
                        case .atLower: if range.lower.isFinite { atLowerEnd = true }
                        case .atUpper: if range.upper.isFinite { atLowerEnd = false }
                        case .fixed:
                            // One value: the lower end's bounds. A `.fixed` that a later
                            // step wrote on a range: the end the point is at, else an end
                            // the range has.
                            if branch == .upperEnd && range.lower != range.upper {
                                atLowerEnd = false
                            } else if range.lower.isFinite {
                                atLowerEnd = true
                            } else if range.upper.isFinite {
                                atLowerEnd = false
                            }
                        case .basic, .free: break
                        }
                    }
                    if let atLowerEnd {
                        status[kept] = atLowerEnd ? keptAtLower : keptAtUpper
                        status[removed] = atLowerEnd ? removedAtLowerEnd : removedAtUpperEnd
                    } else {
                        // `.free`, or a status that names no end the range has: where the
                        // split of 0 puts the two (the rule's third test made sure that
                        // is a bound, or 0 without bounds, for a merged column without
                        // bounds; anywhere else a hint).
                        let zero = Self.splitMergedColumn(
                            z: 0, keptLower: keptLower, keptUpper: keptUpper, removedLower: removedLower,
                            removedUpper: removedUpper, ratio: ratio)
                        status[kept] = Self.nonbasicStatus(at: zero.kept, lower: keptLower, upper: keptUpper)
                        status[removed] = Self.nonbasicStatus(at: zero.removed, lower: removedLower, upper: removedUpper)
                    }
                }
            case .slackColumn(let column, let row, let a, let lower, let upper, let rowLower, let rowUpper):
                // Rule P5, the three cases of §7.2 (the doc comment of `expandBasis(_:)`).
                // For a > 0 the slack's upper bound supplied the widened lower bound and its
                // lower bound the widened upper one; the other way round for a < 0.
                let atSupplierOfLower: BasisStatus = a > 0 ? .atUpper : .atLower
                let atSupplierOfUpper: BasisStatus = a > 0 ? .atLower : .atUpper
                let widenedLower = Self.widenedBound(rowLower, coefficient: a, columnBound: a > 0 ? upper : lower)
                let widenedUpper = Self.widenedBound(rowUpper, coefficient: a, columnBound: a > 0 ? lower : upper)
                // The row as it was when the rule ran: where it was an equation its nonbasic
                // logical is `.fixed`. (Not the original row: a row that an earlier slack
                // of the same row widened is a range here, and that slack's step, undone
                // after this one, has to read the side; it writes `.fixed` itself where its
                // own row was an equation, and so does the step of a side P2 relaxed.)
                let isEquation = rowLower == rowUpper
                let value = point?[column]
                // The side of the widened row that its logical is nonbasic at, where the
                // widened row has that bound.
                var atLowerSide: Bool? = nil
                switch status[n + row] {
                case .atLower: if widenedLower.isFinite { atLowerSide = true }
                case .atUpper: if widenedUpper.isFinite { atLowerSide = false }
                case .fixed:
                    if widenedLower == widenedUpper {
                        atLowerSide = true
                    } else if widenedLower.isFinite && widenedUpper.isFinite {
                        // `.fixed` on a widened row that is a range: a step undone before
                        // this one (a singleton, a forcing or a relaxed row) wrote it for
                        // an equation of the original problem, and the side is not in it.
                        // The value says it (the supplying bound it is nearer to), else the
                        // sign of the row's dual (below 0 leans on the upper side), else
                        // lower.
                        if let value {
                            let supplierOfLower = a > 0 ? upper : lower
                            let supplierOfUpper = a > 0 ? lower : upper
                            atLowerSide = Swift.abs(value - supplierOfLower) <= Swift.abs(value - supplierOfUpper)
                        } else {
                            atLowerSide = !(y != nil && full[row] < 0)
                        }
                    } else if widenedLower.isFinite || widenedUpper.isFinite {
                        atLowerSide = widenedLower.isFinite
                    }
                case .basic, .free: break
                }
                // A slack that is nonbasic with no bound to be at.
                let nonbasicAtLowerFirst: BasisStatus = lower.isFinite ? .atLower : (upper.isFinite ? .atUpper : .free)
                // (γ): the slack basic, the logical nonbasic where the row then sits.
                let rowSide: BasisStatus = isEquation ? .fixed : (rowLower.isFinite ? .atLower : .atUpper)
                if let atLowerSide {
                    // (α)
                    if lower == upper {
                        status[column] = .fixed
                    } else {
                        status[column] = atLowerSide ? atSupplierOfLower : atSupplierOfUpper
                    }
                    status[n + row] = isEquation ? .fixed : (atLowerSide ? .atLower : .atUpper)
                } else if status[n + row] != .basic {
                    // Nonbasic and at no bound the widened row has: handed through, the slack
                    // nonbasic, which keeps the count.
                    status[column] = lower == upper ? .fixed : nonbasicAtLowerFirst
                } else if lower == upper {
                    // (β) with one value.
                    status[column] = .fixed
                } else if let value {
                    // By the value `expandPrimal` gave: (β) on a bound, else (γ).
                    if value == lower {
                        status[column] = .atLower
                    } else if value == upper {
                        status[column] = .atUpper
                    } else if rowLower.isFinite || rowUpper.isFinite {
                        status[column] = .basic
                        status[n + row] = rowSide
                    } else {
                        status[column] = .free
                    }
                } else if rowLower == rowUpper || !(lower.isFinite || upper.isFinite) {
                    // No point. An equation when the rule ran, or a slack without a finite
                    // bound: (γ), unless nothing is finite at all.
                    if rowLower.isFinite || rowUpper.isFinite {
                        status[column] = .basic
                        status[n + row] = rowSide
                    } else {
                        status[column] = .free
                    }
                } else {
                    // No point: (β) at the lower bound first. A hint where the row's
                    // activity would say otherwise.
                    status[column] = nonbasicAtLowerFirst
                }
            case .freeColumnSingleton(let column, let row, _, _, _):
                // Rule P6: the singleton is basic and the logical of its equation is
                // nonbasic, `.fixed`. The row comes back with one basic column, which keeps
                // the count, and that column has one entry, in this row, which is not 0: the
                // expanded basis is nonsingular exactly when the basis so far is
                // (`expanded_basis_injective`, `expanded_basis_surjective` in
                // `FreeColumnSingletons.lean`). `.fixed` is the status in the problem as
                // given: a row whose working bounds are equal was an equation there (a
                // substitution moves both sides alike, and no rule makes a range an
                // equation). The same with and without duals and with and without a point:
                // the singleton's reduced cost is 0 (`own_reduced_cost_zero`), and a free
                // column has no bound to be nonbasic at.
                status[column] = .basic
                status[n + row] = .fixed
            case .doubleton(let row, let removed, let kept, let record):
                // Doubleton equations (MPR-04.3; the doc comment of `expandBasis(_:)` has
                // the cases). The dual of the equation first, as `expandDual` writes it:
                // the same function (MPR-04.1 and MPR-04.2).
                doubletons.leave()
                var leansLower = false
                var leansUpper = false
                if y != nil {
                    (leansLower, leansUpper) = settleDoubletonDual(
                        row: row, kept: kept, record: record, y: &full, waiting: &doubletons)
                }
                // The end x_k rests on, and who supplied it. `status[kept]` is the status
                // in the problem after the step: the reduced one, or what the steps
                // recorded later and undone before made of it.
                let end = Self.doubletonEnd(
                    status: status[kept], leansLower: leansLower, leansUpper: leansUpper, record: record)
                var transferred = false
                if let end { transferred = end == .lower ? record.lowerFromRemoved : record.upperFromRemoved }
                if let end, transferred {
                    // A bound of x_j made the end: x_k is basic and x_j nonbasic on that
                    // bound, its upper one for the lower end where q > 0 and for the upper
                    // end where q < 0 (`doubletonBounds`), `.fixed` where its two bounds
                    // are equal.
                    let atUpper = (end == .lower) == (record.ratio > 0)
                    status[kept] = .basic
                    if record.removedLower == record.removedUpper {
                        status[removed] = .fixed
                    } else {
                        status[removed] = atUpper ? .atUpper : .atLower
                    }
                } else {
                    // x_k basic, free, or on a bound of its own: x_j is basic. On a bound,
                    // x_k gets the status of that bound among its bounds before the step
                    // (`.fixed` only where those are equal), not the one it came with: a
                    // `.fixed` of the reduced basis names a box that is gone.
                    status[removed] = .basic
                    if let end {
                        if record.keptLower == record.keptUpper {
                            status[kept] = .fixed
                        } else {
                            status[kept] = end == .lower ? .atLower : .atUpper
                        }
                    }
                }
                // One basic column more for the row that comes back, and its logical
                // nonbasic: the equation is one in the problem as given too.
                status[n + row] = .fixed
            case .emptyRow(let row):
                status[n + row] = .basic
            case .redundantRow(let row):
                // The row cannot bind: its logical is basic, and its dual (`full[row]`) is the
                // 0 the vector starts with.
                status[n + row] = .basic
            case .duplicateRow(let kept, let removed, let ratio, let lowerFromRemoved, let upperFromRemoved):
                // Rule P7. The dual first, as `expandDual` moves it (the same function
                // decides, on the same number).
                let merged = full[kept]
                if y != nil,
                    Self.duplicateDualGoesToRemoved(
                        merged, lowerFromRemoved: lowerFromRemoved, upperFromRemoved: upperFromRemoved)
                {
                    full[removed] = merged / ratio
                    full[kept] = 0
                    doubletons.wrote(row: removed, &full)
                    doubletons.wrote(row: kept, &full)
                }
                // The end of the merged row that its logical is nonbasic at. `.fixed` (the
                // merged row is an equation) does not say which: the sign of the dual does,
                // and with a dual of 0 or without duals an end of the kept row is taken
                // where there is one, so that no exchange is needed.
                var onLower: Bool? = nil
                switch status[n + kept] {
                case .atLower: onLower = true
                case .atUpper: onLower = false
                case .fixed:
                    if merged > 0 {
                        onLower = true
                    } else if merged < 0 {
                        onLower = false
                    } else {
                        onLower = !(lowerFromRemoved && !upperFromRemoved)
                    }
                case .basic, .free: break
                }
                if let onLower, onLower ? lowerFromRemoved : upperFromRemoved {
                    // The removed row supplied that end: its logical is the nonbasic one, at
                    // the bound that made the end (its other bound for a negative ratio),
                    // `.fixed` where the original row is an equation (as the forcing and the
                    // singleton rows write it), and the kept row's logical is basic. For an
                    // exact pair the basis matrix is the reduced one with the two rows
                    // exchanged and the removed one scaled by the ratio: nonsingular where
                    // the reduced basis is (an argument; the tests factor it, no Lean).
                    let side: BasisStatus = (onLower == (ratio > 0)) ? .atLower : .atUpper
                    status[n + removed] = original.rl[removed] == original.ru[removed] ? .fixed : side
                    status[n + kept] = .basic
                } else {
                    // The kept row supplied it, or the merged row does not bind: the removed
                    // row's logical is basic (one basic column more for one row more).
                    status[n + removed] = .basic
                    // `.fixed` on a kept row that was a range before the removed row gave it
                    // an end: nonbasic at its own end.
                    if let onLower, status[n + kept] == .fixed, lowerFromRemoved || upperFromRemoved,
                        original.rl[kept] != original.ru[kept]
                    {
                        status[n + kept] = onLower ? .atLower : .atUpper
                    }
                }
            case .forcingRow(let row, let atUpper, let columns):
                // Each forced column is nonbasic at the bound it took: the original problem
                // does not fix it, so never `.fixed`. The row's logical is basic unless the
                // exchange below takes it out.
                for forced in columns { status[forced.column] = forced.atLower ? .atLower : .atUpper }
                status[n + row] = .basic
                // Only with duals: from a vector of zeros `forcingDual` would make a dual
                // out of the costs alone. Without them the statuses above are the answer
                // (PRE-08.4): the logical basic, a hint where the row binds.
                if y != nil {
                    // The row's dual, from the vector `expandDual` builds: the same bits.
                    let (dual, attaining) = forcingDual(row: row, atUpper: atUpper, columns: columns, y: full)
                    full[row] = dual
                    doubletons.wrote(row: row, &full)
                    // The exchange. The logical has the reduced cost y_i and is nonbasic
                    // where that is not 0; the column that attains y_i has the reduced cost
                    // 0 and takes its place. `forcingDual` names a column only for a dual
                    // strictly beyond 0, so a dual of 0 and a NaN have none; what is left
                    // to ask is whether the dual is finite. An infinite one is not
                    // representable: no exchange on it.
                    if let attaining, dual.isFinite {
                        status[attaining] = .basic
                        // At the forced bound; on an equation of the original problem that
                        // is `.fixed`. (A `.relaxedRowSide` step of this row, undone later,
                        // leaves `.fixed` as it is; without `.redundantRows` there is none.)
                        let forcedSide: BasisStatus = atUpper ? .atUpper : .atLower
                        status[n + row] = original.rl[row] == original.ru[row] ? .fixed : forcedSide
                    }
                }
            case .relaxedRowSide(let row, let upper):
                // The reduced row has no bound on the relaxed side: its logical, if nonbasic,
                // comes back at the side that was kept. On an equality row of the original
                // problem that is `.fixed`. (A status at the relaxed side, which no engine
                // returns, is handed through: the original row has that bound.)
                let kept: BasisStatus = upper ? .atLower : .atUpper
                if status[n + row] == kept && original.rl[row] == original.ru[row] { status[n + row] = .fixed }
            case .singletonRow(let row, let column, let coefficient, let tightenedLower, let tightenedUpper):
                // If the column rests on the bound this row created, the original problem has
                // no such bound: the column is basic there and the row's logical is the one
                // that is nonbasic.
                let current = status[column]
                var onLower = tightenedLower && (current == .atLower || current == .fixed)
                var onUpper = !onLower && tightenedUpper && (current == .atUpper || current == .fixed)
                if y != nil {
                    // The column's reduced cost under the duals restored so far, and the row's
                    // claim on it: the rule of `expandDual`, from the same function.
                    let claim = singletonClaim(
                        column: column, tightenedLower: tightenedLower, tightenedUpper: tightenedUpper,
                        y: full)
                    let reducedCost = claim.reducedCost
                    let claimsLower = claim.lower
                    let claimsUpper = claim.upper
                    if claimsLower || claimsUpper {
                        full[row] = reducedCost / coefficient
                        doubletons.wrote(row: row, &full)
                    }
                    if current == .fixed {
                        if tightenedLower && tightenedUpper {
                            // Neither bound exists without the row: the column is basic, and the
                            // reduced cost says on which side of the row it leans.
                            onLower = reducedCost >= 0
                            onUpper = !onLower
                        } else {
                            // The row created one of the two bounds the column rests on. The row
                            // carries the column only if it claims the reduced cost; otherwise
                            // the column stays nonbasic on the bound the row did not create.
                            onLower = claimsLower
                            onUpper = claimsUpper
                            if !claimsLower && !claimsUpper {
                                if tightenedLower { status[column] = .atUpper }
                                if tightenedUpper { status[column] = .atLower }
                            }
                        }
                    }
                }
                var logical: BasisStatus? = nil
                if onLower {
                    logical = coefficient > 0 ? .atLower : .atUpper
                } else if onUpper {
                    logical = coefficient > 0 ? .atUpper : .atLower
                }
                if let logical {
                    status[column] = .basic
                    status[n + row] = original.rl[row] == original.ru[row] ? .fixed : logical
                } else {
                    status[n + row] = .basic
                }
            }
        }
        // Kept basic columns first, in the reduced basis's row order, then the ones postsolve added.
        var basic: [Int32] = []
        basic.reserveCapacity(m)
        var listed = [Bool](repeating: false, count: n + m)
        for k in basis.basic {
            let index = Int(k) < reducedN ? Int(columnOrigin[Int(k)]) : n + Int(rowOrigin[Int(k) - reducedN])
            if status[index] == .basic && !listed[index] {
                listed[index] = true
                basic.append(Int32(index))
            }
        }
        for index in 0..<(n + m) where status[index] == .basic && !listed[index] {
            basic.append(Int32(index))
        }
        // Every row that comes back brings one basic column: from statuses with
        // `reduced.m` basic columns the walk makes m of them. Asked of the statuses, which
        // are what the walk reads: the list of a hint may disagree with them and is only an
        // order. (A hint with another number of basic statuses is handed through as it is.
        // One pass over the reduced statuses, in a debug build: O(n + m), as the function.)
        assert(
            basis.status.lazy.filter { $0 == .basic }.count != reduced.m || basic.count == m,
            "expandBasis: \(basic.count) basic columns for \(m) rows")
        return Basis(status: status, basic: basic)
    }

    /// Maps a basis of the original problem to a starting basis of the reduced one.
    ///
    /// The result is a hint: it can have more or fewer than `reduced.m` basic columns when the
    /// two problems differ in which rows were removed, and the simplex engine repairs it. The
    /// same holds for a logical that the original basis has at a side rule P2 relaxed: the
    /// status is kept (§7.6), names a bound the reduced row does not have, and is repaired.
    ///
    /// The statuses of a forcing row's logical and of the columns the row fixed (rule P3) are
    /// dropped with them, whichever of them the original basis has basic.
    ///
    /// A slack column (rule P5) is dropped, and its row's logical gets the status it has in
    /// the widened row, the inverse of the three cases of `expandBasis(_:)`: nonbasic slack
    /// and nonbasic logical, the logical at the widened bound that the slack's bound
    /// supplied; nonbasic slack and basic logical, basic; basic slack, basic. So an expanded
    /// basis reduces to the basis it came from.
    ///
    /// A free column singleton (rule P6) and its row are dropped with their statuses, and
    /// no kept status changes for them: `expandBasis` wrote those two statuses only, so an
    /// expanded basis reduces to the basis it came from. A basis of the problem as given
    /// that has the singleton nonbasic, or the row's logical basic, loses that with them.
    ///
    /// A doubleton equation (v0.2 §7.8) and the column it removed are dropped. Where the
    /// removed column is nonbasic on a bound that gave the kept column's box an end and the
    /// kept column is basic, the kept column gets that end, `.fixed` where its box after the
    /// step is one value: the inverse of `expandBasis(_:)`, so an expanded basis has
    /// `reduced.m` basic columns again. In a basis of the problem as given that has the two
    /// columns so for a bound that gave no end, the kept column stays basic: a basic column
    /// too many, as a hint may have.
    ///
    /// A duplicate row (rule P7) is dropped. Where its logical is nonbasic and the kept
    /// row's is basic, the kept row's logical gets the end of the merged row that the
    /// removed row's bound made (`.fixed` for a removed equation); a bound that made no
    /// end changes nothing, and the result then has a basic column too many, as a hint
    /// may. Whether an expanded basis reduces to the basis it came from: it does on the
    /// pairs by hand (tested) and did for 599 of 600 bases on the planted instances
    /// (measured, `duplicateRowsPostsolveTheBasis`; the one that did not was not looked
    /// into). Known not to: a `.fixed` logical of a merged equation that has an end from
    /// each row comes back at that end, `.atLower` or `.atUpper` (the step does not say
    /// that the merged row is an equation).
    ///
    /// A merged column (rule P8): the removed column is dropped and the kept one is basic
    /// if either of the two is; otherwise nonbasic at the end of the merged range that the
    /// two statuses compose (both on the bounds that make the lower end, or the upper one;
    /// `.fixed` where the range is one value), and where they compose none at the merged
    /// column's bound nearest zero, `.free` without bounds: a hint (§7.6). The merge steps
    /// are taken in the order they were recorded, as `reducePrimal` takes them. An
    /// expanded basis reduces to the basis it came from (tested on the pairs by hand and
    /// counted on the planted instances).
    public func reduceBasis(_ basis: Basis) -> Basis {
        if isIdentityMapping { return basis }
        let n = original.n
        guard basis.status.count == n + original.m else { return .allLogical(for: reduced) }
        var status = basis.status
        for step in steps {
            switch step {
            case .fixedColumn, .emptyColumn, .emptyRow, .redundantRow, .forcingRow, .dominatedColumn,
                .freeColumnSingleton:
                // The column or the row is not in the reduced problem: its status is dropped.
                // (A forcing row: the row and every column it fixed. A free column singleton:
                // the column and its row.)
                continue
            case .doubleton(_, let removed, let kept, let record):
                // The inverse of `expandBasis` for a doubleton equation (MPR-04.3): the row
                // and the removed column x_j are dropped. Where x_k is basic and x_j on a
                // bound that gave the box of x_k one of its ends, x_k is on that end in the
                // problem after the step. (On a bound that gave none, x_k is not on an end
                // of its box, or at most by a tie: its status stays, one basic column too
                // many, a hint.)
                guard status[kept] == .basic else { continue }
                let onLower: Bool
                switch status[removed] {
                case .atLower: onLower = record.ratio < 0
                case .atUpper: onLower = record.ratio > 0
                case .basic, .free, .fixed: continue
                }
                guard onLower ? record.lowerFromRemoved : record.upperFromRemoved else { continue }
                if record.keptLowerAfter == record.keptUpperAfter {
                    status[kept] = .fixed
                } else {
                    status[kept] = onLower ? .atLower : .atUpper
                }
            case .mergedColumn(
                let kept, let removed, let ratio, let keptLower, let keptUpper, let removedLower, let removedUpper):
                // The inverse of `expandBasis` for rule P8: the removed column is dropped
                // and the kept column gets the merged column's status. Basic if either is.
                let ofKept = status[kept]
                let ofRemoved = status[removed]
                if ofKept == .basic || ofRemoved == .basic {
                    status[kept] = .basic
                    continue
                }
                guard
                    let range = PresolveWorkspace.mergedBounds(
                        keptLower: keptLower, keptUpper: keptUpper, removedLower: removedLower,
                        removedUpper: removedUpper, ratio: ratio)
                else { continue }
                // The end that the two statuses compose, where the range has it.
                let removedOnLowerEnd = ofRemoved == .fixed || ofRemoved == (ratio > 0 ? .atLower : .atUpper)
                let removedOnUpperEnd = ofRemoved == .fixed || ofRemoved == (ratio > 0 ? .atUpper : .atLower)
                if range.lower == range.upper {
                    status[kept] = .fixed
                } else if (ofKept == .atLower || ofKept == .fixed) && removedOnLowerEnd && range.lower.isFinite {
                    status[kept] = .atLower
                } else if (ofKept == .atUpper || ofKept == .fixed) && removedOnUpperEnd && range.upper.isFinite {
                    status[kept] = .atUpper
                } else {
                    // No end: the merged column's bound nearest zero, a hint (§7.6).
                    status[kept] = Basis.nonbasicStatus(lower: range.lower, upper: range.upper)
                }
            case .duplicateRow(let kept, let removed, let ratio, let lowerFromRemoved, let upperFromRemoved):
                // The inverse of `expandBasis` for rule P7: the removed row's logical is
                // dropped. Where it is nonbasic and the kept row's is basic, the merged row
                // sits on the end that the removed row's bound made, if it made one.
                guard status[n + kept] == .basic else { continue }
                switch status[n + removed] {
                case .atLower, .atUpper:
                    let onLower = (status[n + removed] == .atLower) == (ratio > 0)
                    if onLower ? lowerFromRemoved : upperFromRemoved {
                        status[n + kept] = onLower ? .atLower : .atUpper
                    }
                case .fixed:
                    // The removed row is an equation, and then the merged row is one.
                    status[n + kept] = .fixed
                case .basic, .free: break
                }
            case .slackColumn(let column, let row, let a, let lower, let upper, _, _):
                // The inverse of `expandBasis` for rule P5: the column is dropped, and the
                // logical of its row gets the status it has in the widened row.
                let slack = status[column]
                let logical = status[n + row]
                if slack == .basic {
                    // (γ), and a basis that has both basic: the reduced logical is basic.
                    status[n + row] = .basic
                } else if logical != .basic {
                    // (α): the widened row sits on the bound that the slack's bound supplies.
                    switch slack {
                    case .atLower: status[n + row] = a > 0 ? .atUpper : .atLower
                    case .atUpper: status[n + row] = a > 0 ? .atLower : .atUpper
                    default:
                        // A fixed (or free) slack supplies both sides: the row's own side
                        // stays; `.fixed` stays where the widened row is an equation too.
                        if logical == .fixed && lower != upper { status[n + row] = .atLower }
                    }
                }
                // (β): the slack nonbasic and the logical basic: nothing changes.
            case .relaxedRowSide(let row, let upper):
                // The inverse of `expandBasis`: in the reduced problem the row has one bound,
                // and the `.fixed` logical of an equality row is at that bound. (For a row
                // removed later the singleton step below then reads the side the row had.)
                if status[n + row] == .fixed { status[n + row] = upper ? .atLower : .atUpper }
            case .singletonRow(let row, let column, let coefficient, _, _):
                // The inverse of `expandBasis`: a column that was basic because the row's logical
                // was nonbasic rests, in the reduced problem, on the bound the row implies.
                let logical = status[n + row]
                guard logical != .basic, status[column] == .basic else { continue }
                switch logical {
                case .atLower: status[column] = coefficient > 0 ? .atLower : .atUpper
                case .atUpper: status[column] = coefficient > 0 ? .atUpper : .atLower
                default: status[column] = .atLower
                }
            }
        }
        var reducedStatus: [BasisStatus] = []
        reducedStatus.reserveCapacity(reduced.n + reduced.m)
        for origin in columnOrigin { reducedStatus.append(status[Int(origin)]) }
        for origin in rowOrigin { reducedStatus.append(status[n + Int(origin)]) }
        var basic: [Int32] = []
        for (k, s) in reducedStatus.enumerated() where s == .basic { basic.append(Int32(k)) }
        return Basis(status: reducedStatus, basic: basic)
    }
}

extension CompiledLP {
    /// Reduced costs `d = c − Aᵀy` of the minimization form for the given row duals: `n`
    /// structural entries followed by the `m` logical ones, which equal `y` (§5.5).
    public func reducedCosts(forDuals y: [Double]) -> [Double] {
        var d = [Double](repeating: 0, count: n + m)
        for j in 0..<n {
            var value = c[j]
            for p in a.colStart[j]..<a.colStart[j + 1] {
                value -= a.values[p] * y[Int(a.rowIndex[p])]
            }
            d[j] = value
        }
        for i in 0..<m { d[n + i] = y[i] }
        return d
    }
}
