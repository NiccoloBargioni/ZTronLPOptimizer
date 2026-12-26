# MPR-03.6, the code: the primal postsolve of a doubleton, the rows "as they were" for the
# steps of P5 and P6 that are recorded on a rewritten row, and the rule's call in the pass.
# The tests are seen red against the state of kit MPR-03.5 (no stub is needed: they call
# nothing that does not exist there).
W = 'Sources/ZTronLPCore/Model/PresolveWorkspace.swift'
P = 'Sources/ZTronLPCore/Model/Presolve.swift'
F = 'Sources/ZTronLPCore/Model/PresolveRules+FreeColumnSingletons.swift'
D = 'Sources/ZTronLPCore/Model/PresolveRules+Doubleton.swift'

EDITS = [
    # --- The workspace: the rows as recorded, and the rule's call in the pass. ---
    ('replace', W,
     '''    /// What the rules did, in the order they did it; postsolve walks it in reverse.
    var steps: [Presolve.Step]
''',
     '''    /// What the rules did, in the order they did it; postsolve walks it in reverse.
    var steps: [Presolve.Step]
    /// The row of a step whose postsolve reads its row "as it was" (a slack column of rule
    /// P5, a free column singleton of rule P6), kept where the row was no longer the
    /// compiled one when the step was recorded (MPR-03.6): by the step's index in `steps`,
    /// the entries the working matrix had in the row then. `record` writes it. Empty
    /// unless a doubleton equation rewrote a row before P5 or P6 took a column from it; a
    /// row that is rewritten only after its step was recorded was the compiled row then,
    /// and has no entry here.
    private(set) var rowsAsRecorded: [Int: Presolve.StepRow] = [:]
'''),
    ('replace', W,
     '''        if let step, removing { steps.append(step) }
        statistics.count(step, rule: rule, boundsTightened: boundsTightened)
''',
     '''        if let step, removing {
            if !editedRows.isEmpty {
                // The steps whose postsolve sums a row over the columns it had: on a row
                // that the overlay has changed, the sum must read what the rule read.
                switch step {
                case .slackColumn(_, let row, _, _, _, _, _), .freeColumnSingleton(_, let row, _, _, _):
                    if editedRows.contains(row) {
                        var columns: [Int32] = []
                        var values: [Double] = []
                        for entry in entries(ofRow: row) {
                            columns.append(entry.column)
                            values.append(entry.value)
                        }
                        rowsAsRecorded[steps.count] = Presolve.StepRow(columns: columns, values: values)
                    }
                default:
                    break
                }
            }
            steps.append(step)
        }
        statistics.count(step, rule: rule, boundsTightened: boundsTightened)
'''),
    ('replace', W,
     '''            // [The doubleton equations' place in the pass of mode `.reduceMILP` (§7.7,
            // MPR-01.3): after P5 and P6, before the empty rows and columns. No rule yet.]
            if let reason = emptyRows() { return .infeasible(reason) }
''',
     '''            // The doubleton equations (§7.8; their place in the pass: §7.7, MPR-01.3, after
            // P5 and P6, before the empty rows and columns). Only in mode `.reduceMILP` and
            // when `rules` names the rule (`doubletonEquations()` has the gate); bounds that
            // cross when a column takes over its partner's end the run.
            if let reason = doubletonEquations() { return .infeasible(reason) }
            if let reason = emptyRows() { return .infeasible(reason) }
'''),
    ('replace', W,
     '''            columnOrigin: columnOrigin, rowOrigin: rowOrigin, steps: steps, removedValue: removedValue,
            unboundedColumn: unboundedColumn, unboundedDirection: unboundedDirection,
            statistics: statistics, usedRulesBeyondV01: usedRulesBeyondV01,
            // Mode `.reduceMILP` owes no dual postsolve (MPR-01.6).
            hasDualPostsolve: !tightensWhereItRemoves,
''',
     '''            columnOrigin: columnOrigin, rowOrigin: rowOrigin, steps: steps, removedValue: removedValue,
            unboundedColumn: unboundedColumn, unboundedDirection: unboundedDirection,
            statistics: statistics, usedRulesBeyondV01: usedRulesBeyondV01,
            // Mode `.reduceMILP` owes no dual postsolve (MPR-01.6).
            hasDualPostsolve: !tightensWhereItRemoves, rowsAsRecorded: rowsAsRecorded,
'''),

    # --- The result: the rows as recorded. ---
    ('replace', P,
     '''    private let steps: [Step]
    /// Value of every removed column, indexed by original column; 0 for kept columns.
''',
     '''    private let steps: [Step]
    /// The row of a step of rule P5 or P6 that was recorded on a row a doubleton equation
    /// had rewritten (MPR-03.6), by the step's index: the entries the primal postsolve sums
    /// instead of the compiled row's. Empty for every presolve without such a step.
    private let rowsAsRecorded: [Int: StepRow]
    /// Value of every removed column, indexed by original column; 0 for kept columns.
'''),
    ('replace', P,
     '''        unboundedDirection: Double, statistics: Statistics = Statistics(), usedRulesBeyondV01: Bool = false,
        hasDualPostsolve: Bool = true, cliqueTable: CliqueTable? = nil
    ) {
        self.cliqueTable = cliqueTable
''',
     '''        unboundedDirection: Double, statistics: Statistics = Statistics(), usedRulesBeyondV01: Bool = false,
        hasDualPostsolve: Bool = true, rowsAsRecorded: [Int: StepRow] = [:], cliqueTable: CliqueTable? = nil
    ) {
        self.cliqueTable = cliqueTable
        self.rowsAsRecorded = rowsAsRecorded
'''),
    ('replace', P,
     '''    /// One entry of a column that a doubleton equation removed: a row and the entry there.
''',
     '''    /// A row as the working matrix had it when a step was recorded: its columns and the
    /// entries there, in the order of the row view (`PresolveWorkspace.entries(ofRow:)`),
    /// the columns that had left the problem by then among them.
    struct StepRow: Sendable, Equatable {
        let columns: [Int32]
        let values: [Double]
    }

    /// One entry of a column that a doubleton equation removed: a row and the entry there.
'''),

    # --- The primal postsolve. ---
    ('replace', P,
     '''    /// of its own, which is then the z that is split. O(1) per merge.
    public func expandPrimal(_ x: [Double]) -> [Double] {
''',
     '''    /// of its own, which is then the z that is split. O(1) per merge.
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
'''),
    ('replace', P,
     '''                branch(split.branch)
                return (split.kept, split.removed)
            })
    }
''',
     '''                branch(split.branch)
                return (split.kept, split.removed)
            },
            doubleton: { kept, record in Self.doubletonValue(kept: kept, record: record) })
    }
'''),
    ('replace', P,
     '''                Self.mergedColumnRay(
                    direction: direction, keptLower: keptLower, keptUpper: keptUpper, removedLower: removedLower,
                    removedUpper: removedUpper, ratio: ratio)
            })
    }
''',
     '''                Self.mergedColumnRay(
                    direction: direction, keptLower: keptLower, keptUpper: keptUpper, removedLower: removedLower,
                    removedUpper: removedUpper, ratio: ratio)
            },
            doubleton: { kept, record in Self.doubletonRay(kept: kept, record: record) })
    }

    /// The value of a column that a doubleton equation removed, from the value of its
    /// partner (MPR-03.6; `D1_row_iff`, `D5_expanded_feasible_of_reduced` in
    /// `DoubletonEquations.lean`), with the numbers the step recorded when it fired:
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
    /// Nothing is clamped to the bounds of x_j: the bounds x_k took over keep the value
    /// inside them, to within `|q|` times the rounding of the end that moved (MPR-03.4).
    static func doubletonValue(kept x: Double, record: DoubletonRecord) -> Double {
        if record.integral { return record.constant.addingProduct(-record.ratio, x) }
        return record.rhs.addingProduct(-record.keptCoefficient, x) / record.removedCoefficient
    }

    /// The direction of a column that a doubleton equation removed, from the direction of
    /// its partner: the homogeneous form of `doubletonValue`, `−a_k·d_k / a_j` (two integer
    /// columns: `−q̂·d_k`), which keeps the equation along the ray.
    static func doubletonRay(kept direction: Double, record: DoubletonRecord) -> Double {
        if record.integral { return -record.ratio * direction }
        return -(record.keptCoefficient * direction) / record.removedCoefficient
    }
'''),
    ('replace', P,
     '''            _ z: Double, _ keptLower: Double, _ keptUpper: Double, _ removedLower: Double, _ removedUpper: Double,
            _ ratio: Double
        ) -> (kept: Double, removed: Double)
    ) {
        let hasOne = steps.contains { step in
            if case .slackColumn = step { return true }
            if case .freeColumnSingleton = step { return true }
            if case .mergedColumn = step { return true }
            return false
        }
''',
     '''            _ z: Double, _ keptLower: Double, _ keptUpper: Double, _ removedLower: Double, _ removedUpper: Double,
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
'''),
    ('replace', P,
     '''        let aT = original.aT
        for step in steps.reversed() {
            switch step {
            case .fixedColumn(let column, _), .emptyColumn(let column, _, _), .dominatedColumn(let column, _, _):
                present[column] = true
            case .forcingRow(_, _, let columns):
                for forced in columns { present[forced.column] = true }
            case .mergedColumn(
                let kept, let removed, let ratio, let keptLower, let keptUpper, let removedLower, let removedUpper):
                // Rule P8, the merge: the entry of the kept column is the merged column's,
''',
     '''        let aT = original.aT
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
'''),
    ('replace', P,
     '''                // either, and its range is in `rowLower`, `rowUpper`.)
                var activity = 0.0
                for p in aT.colStart[row]..<aT.colStart[row + 1] where present[Int(aT.rowIndex[p])] {
                    activity += aT.values[p] * full[Int(aT.rowIndex[p])]
                }
                full[column] = slack(activity, coefficient, lower, upper, rowLower, rowUpper)
''',
     '''                // either, and its range is in `rowLower`, `rowUpper`.)
                let activity = rowSum(index, row, full, present)
                full[column] = slack(activity, coefficient, lower, upper, rowLower, rowUpper)
'''),
    ('replace', P,
     '''                // column that left before is not in the sum; `rhs` holds its product.
                var activity = 0.0
                for p in aT.colStart[row]..<aT.colStart[row + 1] where present[Int(aT.rowIndex[p])] {
                    activity += aT.values[p] * full[Int(aT.rowIndex[p])]
                }
                full[column] = freeSingleton(activity, coefficient, rhs)
                present[column] = true
            case .doubleton(_, let removed, _, _):
                // The column was in the problem before this step. [Its value: MPR-03.6.]
                present[removed] = true
            }
''',
     '''                // column that left before is not in the sum; `rhs` holds its product.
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
'''),
    ('replace', P,
     '''            /// The rules of mode `.reduceMILP` (v0.2 §7.7): those of `all`, and doubleton
            /// equations (§7.8). The member `.doubletonEquations` has no rule behind it yet
            /// (group MPR-03), so until then a run under this set does what a run under
            /// `all` does.
''',
     '''            /// The rules of mode `.reduceMILP` (v0.2 §7.7): those of `all`, and doubleton
            /// equations (§7.8; in the pass since MPR-03.6, with a primal postsolve and no
            /// dual one). The rule runs in mode `.reduceMILP` alone: in every other mode a
            /// run under this set does what a run under `all` does.
'''),

    ('replace', P,
     '''    /// value that closes its row, which is the one it had where the point satisfies that
    /// row). O(reduced columns).
''',
     '''    /// value that closes its row, which is the one it had where the point satisfies that
    /// row; a column that a doubleton equation removed, MPR-03.6: the value its equation
    /// gives it from its partner's, which is the one it had where the point satisfies the
    /// equation). O(reduced columns).
'''),

    # --- The promise check of the implied free columns reads the same rows. ---
    ('replace', F,
     '''        let aT = lp.aT
        for step in steps.reversed() {
            switch step {
            case .fixedColumn(let column, _), .emptyColumn(let column, _, _), .dominatedColumn(let column, _, _):
                present[column] = true
''',
     '''        let aT = lp.aT
        for index in steps.indices.reversed() {
            let step = steps[index]
            switch step {
            case .fixedColumn(let column, _), .emptyColumn(let column, _, _), .dominatedColumn(let column, _, _):
                present[column] = true
'''),
    ('replace', F,
     '''                var least = 0.0
                var most = 0.0
                for p in aT.range(ofColumn: row) {
                    let k = Int(aT.rowIndex[p])
                    let w = aT.values[p]
                    guard present[k], k != column, !(w == 0) else { continue }
                    least = Self.addingOutward(least, w, w > 0 ? boxLower[k] : boxUpper[k], down: true)
                    most = Self.addingOutward(most, w, w > 0 ? boxUpper[k] : boxLower[k], down: false)
                }
''',
     '''                var least = 0.0
                var most = 0.0
                // The row as the rule read it: the compiled one, or what `record` kept of a
                // row that a doubleton equation had rewritten by then (MPR-03.6).
                func add(_ k: Int, _ w: Double) {
                    guard present[k], k != column, !(w == 0) else { return }
                    least = Self.addingOutward(least, w, w > 0 ? boxLower[k] : boxUpper[k], down: true)
                    most = Self.addingOutward(most, w, w > 0 ? boxUpper[k] : boxLower[k], down: false)
                }
                if let recorded = rowsAsRecorded[index] {
                    for (position, k) in recorded.columns.enumerated() { add(Int(k), recorded.values[position]) }
                } else {
                    for p in aT.range(ofColumn: row) { add(Int(aT.rowIndex[p]), aT.values[p]) }
                }
'''),

    # --- The rule's file: what is no longer "not yet". ---
    ('replace', D,
     '''    /// The doubleton equations, one pass over the rows (§7.8; in the pass of mode
    /// `.reduceMILP` after P6, §7.4). Returns a reason where the problem has no point.
''',
     '''    /// The doubleton equations, one pass over the rows (§7.8; in the pass of mode
    /// `.reduceMILP` after P6, §7.4: `runPasses` calls it there since MPR-03.6, when the
    /// primal postsolve of the step came). Returns a reason where the problem has no point.
'''),
]
