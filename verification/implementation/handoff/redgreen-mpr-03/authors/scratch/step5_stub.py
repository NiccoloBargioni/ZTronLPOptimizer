# MPR-03.5, the stub the tests are seen red against: the step, its record, the outcome type
# and the functions exist and compile; `substitute(doubleton:)` refuses every row and writes
# nothing, and the pass does nothing.
C = 'Sources/ZTronLPCore/Constants.swift'
D = 'Sources/ZTronLPCore/Model/PresolveRules+Doubleton.swift'
P = 'Sources/ZTronLPCore/Model/Presolve.swift'
F = 'Sources/ZTronLPCore/Model/PresolveRules+FreeColumnSingletons.swift'

CONSTANTS = '''    /// `PresolveWorkspace.doubletonCoefficientRatio`: the largest ratio between a
    /// coefficient that the substitution of a doubleton equation writes into a row and any
    /// coefficient the row had before, either way round (§7.8: "no new coefficient differs
    /// from the old ones of its row by more than 1e8 in ratio"). A substitution that would
    /// exceed it is not made.
    /// Protects (a judgement, not proved: D9 (d) of `DoubletonEquations.lean`): a row from
    /// a coefficient eight digits away from its others, which an engine's scaling and
    /// tolerances then misread.
    static let doubletonCoefficientRatio = 1e8

    /// `PresolveWorkspace.doubletonCancellationUnits`: how many rounding units (2⁻⁵³) of
    /// the product `a_rj·q` a coefficient `a_rk − a_rj·q` may have in magnitude and still be
    /// read as a cancellation, and dropped: 4. The rounding of q alone puts up to one unit
    /// of the product into the difference, and coefficients given in decimals up to two
    /// more (`0.3 − 3·0.1` is 2.8e-17, half a unit of 0.3).
    /// Protects: a row from an entry of rounding size that stands for 0, and the 1e8 limit
    /// from refusing a substitution because of it.
    static let doubletonCancellationUnits = 4.0

    /// `PresolveWorkspace.doubletonWorkPerEntry` and `doubletonWorkFloor`: one pass of the
    /// doubleton equations stops taking rows once it has read this many entries per stored
    /// entry of the problem, plus the floor (the form of M1's limit).
    /// Protects: the presolve from a pass that costs more than linear time on a problem
    /// made of long chains through long rows.
    static let doubletonWorkPerEntry = 20
    static let doubletonWorkFloor = 10_000

    // MARK: - Probing
'''

STEP_OLD = '''        case mergedColumn(
            kept: Int, removed: Int, ratio: Double, keptLower: Double, keptUpper: Double, removedLower: Double,
            removedUpper: Double)
    }
'''

STEP_NEW = '''        case mergedColumn(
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
        /// Whether the lower bound of the kept column after the step is the end a bound of
        /// the removed column gave it (`false`: its own bound, also where the two agree).
        let lowerFromRemoved: Bool
        /// The same for the upper bound.
        let upperFromRemoved: Bool
    }

    /// One entry of a column that a doubleton equation removed: a row and the entry there.
    struct DoubletonEntry: Sendable, Equatable {
        let row: Int
        let coefficient: Double
    }
'''

OUTCOME = '''
// MARK: - MPR-03.5: the substitution

extension PresolveWorkspace {
    /// What `substitute(doubleton:)` did.
    enum DoubletonOutcome: Sendable, Equatable {
        /// The row and the column have left, the step is recorded.
        case substituted
        /// The substitution was not made, and nothing has changed.
        case refused(DoubletonRefusal)
        /// The bounds the kept column takes over cross: the problem has no point.
        case infeasible(String)
    }

    /// Why a substitution was not made.
    enum DoubletonRefusal: Sendable, Equatable {
        /// A coefficient it would write into `row` breaks the 1e8 limit.
        case coefficientRatio(row: Int)
        /// A number it would write is not finite (a coefficient, a row bound's shift, a
        /// cost, an end of a bound).
        case notFinite
    }

    /// `CoreConstants.doubletonCoefficientRatio`, 1e8.
    static let doubletonCoefficientRatio = CoreConstants.doubletonCoefficientRatio
    /// `CoreConstants.doubletonCancellationUnits`, 4.
    static let doubletonCancellationUnits = CoreConstants.doubletonCancellationUnits
    /// `CoreConstants.doubletonWorkPerEntry`, 20, and `doubletonWorkFloor`, 10,000.
    static let doubletonWorkPerEntry = CoreConstants.doubletonWorkPerEntry
    static let doubletonWorkFloor = CoreConstants.doubletonWorkFloor
'''

STUB = OUTCOME + '''
    /// STUB of step MPR-03.5: refuses every row and writes nothing.
    mutating func substitute(doubleton: Doubleton, work: inout Int) -> DoubletonOutcome {
        .refused(.notFinite)
    }

    /// STUB of step MPR-03.5: does nothing.
    mutating func doubletonEquations() -> String? {
        nil
    }
}
'''

EDITS = [
    ('replace', C, '    // MARK: - Probing\n', CONSTANTS),
    ('replace', P, STEP_OLD, STEP_NEW),
    # The switches over the steps, each with the smallest case that compiles and is right
    # for a step nothing records yet.
    ('replace', P,
     '''            case .freeColumnSingleton?:
                // One firing of `.freeColumnSingletons`: the column and its row.
                rowsRemoved += 1
                columnsRemoved += 1
''',
     '''            case .freeColumnSingleton?:
                // One firing of `.freeColumnSingletons`: the column and its row.
                rowsRemoved += 1
                columnsRemoved += 1
            case .doubleton?:
                // One firing of `.doubletonEquations`: the equation and the column it
                // defined. The ends its partner took over come in `boundsTightened`.
                rowsRemoved += 1
                columnsRemoved += 1
'''),
    ('replace', P,
     '''                full[column] = freeSingleton(activity, coefficient, rhs)
                present[column] = true
            }
        }
    }
''',
     '''                full[column] = freeSingleton(activity, coefficient, rhs)
                present[column] = true
            case .doubleton(_, let removed, _, _):
                // The column was in the problem before this step. [Its value: MPR-03.6.]
                present[removed] = true
            }
        }
    }
'''),
    ('replace', P,
     '''            case .freeColumnSingleton:
                // Rule P6: the row's dual was written before the walk
''',
     '''            case .doubleton:
                // Doubleton equations (MPR-03.5): the removed equation keeps the 0 the
                // vector starts with, which is not its dual; the duals of this step are
                // MPR-04. The rule runs in mode `.reduceMILP` only, which owes no dual
                // postsolve (`hasDualPostsolve`).
                continue
            case .freeColumnSingleton:
                // Rule P6: the row's dual was written before the walk
'''),
    ('replace', P,
     '''                status[column] = .basic
                status[n + row] = .fixed
            case .emptyRow(let row):
                status[n + row] = .basic
''',
     '''                status[column] = .basic
                status[n + row] = .fixed
            case .doubleton(let row, let removed, _, _):
                // Doubleton equations (MPR-03.5), until MPR-04 says which of the two
                // columns is basic: the removed column basic and the logical of its
                // equation `.fixed`, which keeps the count (one row more, one basic
                // column more). A start for an engine, not an optimal basis; mode
                // `.reduceMILP` owes none (`hasDualPostsolve`).
                status[removed] = .basic
                status[n + row] = .fixed
            case .emptyRow(let row):
                status[n + row] = .basic
'''),
    ('replace', P,
     '''            case .fixedColumn, .emptyColumn, .emptyRow, .redundantRow, .forcingRow, .dominatedColumn,
                .freeColumnSingleton:
''',
     '''            case .fixedColumn, .emptyColumn, .emptyRow, .redundantRow, .forcingRow, .dominatedColumn,
                .freeColumnSingleton, .doubleton:
'''),
    ('replace', F,
     '''            case .slackColumn(let column, _, _, _, _, _, _):
                present[column] = true
''',
     '''            case .slackColumn(let column, _, _, _, _, _, _):
                present[column] = true
            case .doubleton(_, let removed, _, _):
                // The column was in the problem before the step, with the bounds it left
                // with (its partner took them over: MPR-03.4).
                present[removed] = true
'''),
    ('append', D, STUB),
    # An exhaustive switch over the steps in a test helper of the suite `PresolveTests`.
    ('replace', 'Tests/ZTronLPCoreTests/PresolveTests.swift',
     '''            // rule; the case is here because the switch is exhaustive.
            case .mergedColumn: break
''',
     '''            // rule; the case is here because the switch is exhaustive.
            case .mergedColumn: break
            // Doubleton equations (MPR-03.5): no run that asks for this helper names the
            // rule; the case is here because the switch is exhaustive.
            case .doubleton: break
'''),
]
