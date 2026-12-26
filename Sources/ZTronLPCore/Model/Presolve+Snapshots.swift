// The snapshots of an audited presolve run (specification v0.2 §13.1, defense D1, step
// DEF-01.7): per recorded step the working bounds, row bounds, costs and active flags from
// before it, from which `Presolve.problem(beforeStep:)` rebuilds the problem the step was
// applied to. Kept only where `Presolve.Options.keepsSnapshots` is set, which a solve does
// under the `.presolve` audit (`Options.auditing(_:)`); without it nothing here runs, and a
// recorded step asks only whether its run has a trail (`PresolveWorkspace.trail`).

extension Presolve {
    /// The working state of a presolve run between two steps.
    package struct Snapshot: Sendable, Equatable {
        /// Working column bounds and costs, indexed by original column.
        package let xl: [Double]
        package let xu: [Double]
        package let c: [Double]
        /// The working objective constant.
        package let c0: Double
        /// Working row bounds, indexed by original row.
        package let rl: [Double]
        package let ru: [Double]
        /// Whether a column, a row is still in the problem.
        package let columnActive: [Bool]
        package let rowActive: [Bool]
        /// The rule that recorded the step this state is from before; the empty set for
        /// the state after the last step.
        package let rule: Options.Rules

        /// The same state, as the one before a step that `rule` recorded.
        func before(_ rule: Options.Rules) -> Snapshot {
            Snapshot(
                xl: xl, xu: xu, c: c, c0: c0, rl: rl, ru: ru, columnActive: columnActive, rowActive: rowActive,
                rule: rule)
        }
    }

    /// The states one run keeps, in the order of its steps: `states[k]` is the working state
    /// right after step k was recorded, with the rule that recorded it. A stored property of
    /// the run's workspace, so a run writes to its own and to no other's, and passes that start
    /// again from the problem as given start with an empty one.
    struct SnapshotTrail: Sendable {
        /// `nil` once a step's state could not be kept: the run then has no snapshots.
        private(set) var states: [Snapshot]? = []

        /// Keeps `state` as the one after the step recorded last; `nil` drops the trail.
        mutating func keep(_ state: Snapshot?) {
            guard let state else {
                states = nil
                return
            }
            states?.append(state)
        }

        /// The snapshots of a run on `lp` that ended in the state `last`: entry k is the state
        /// before step k, the first of them `lp`'s own, and the entry after the last step is
        /// `last`, from which the reduced problem was built. `nil` where the trail was dropped.
        func snapshots(of lp: CompiledLP, endingIn last: Snapshot) -> [Snapshot]? {
            guard let states else { return nil }
            var result: [Snapshot] = []
            result.reserveCapacity(states.count + 1)
            var before = Snapshot(
                xl: lp.xl, xu: lp.xu, c: lp.c, c0: lp.c0, rl: lp.rl, ru: lp.ru,
                columnActive: [Bool](repeating: true, count: lp.n), rowActive: [Bool](repeating: true, count: lp.m),
                rule: [])
            for after in states {
                result.append(before.before(after.rule))
                before = after
            }
            result.append(last)
            return result
        }
    }

    /// The problem step `k` was applied to, rebuilt from the snapshot before it: the rows
    /// and columns that were active then, in the original order, with the entries of the
    /// original matrix that lie in them and the working bounds, row bounds, costs and
    /// objective constant of then; built as the reduced problem is built from the final
    /// state. `problem(beforeStep: 0)` is the original entry for entry, and
    /// `problem(beforeStep: stepCount)` the reduced problem. `nil` for a presolve without
    /// snapshots and for a `k` outside `0...stepCount`.
    ///
    /// A change of the working state that no step records (an integer column's rounded bound)
    /// belongs, here, to the step recorded after it, and after the last step to the reduced
    /// problem.
    package func problem(beforeStep k: Int) -> CompiledLP? {
        rebuilt(beforeStep: k)?.problem
    }

    /// `problem(beforeStep:)` with the original indices of its columns and rows.
    func rebuilt(beforeStep k: Int) -> (problem: CompiledLP, columns: [Int32], rows: [Int32])? {
        guard let snapshots, snapshots.indices.contains(k) else { return nil }
        let state = snapshots[k]
        let a = original.a
        var newRow = [Int32](repeating: -1, count: original.m)
        var rows: [Int32] = []
        for i in 0..<original.m where state.rowActive[i] {
            newRow[i] = Int32(rows.count)
            rows.append(Int32(i))
        }
        var columns: [Int32] = []
        for j in 0..<original.n where state.columnActive[j] { columns.append(Int32(j)) }
        var colStart = [Int](repeating: 0, count: columns.count + 1)
        var rowIndex: [Int32] = []
        var values: [Double] = []
        for (position, origin) in columns.enumerated() {
            let j = Int(origin)
            for p in a.colStart[j]..<a.colStart[j + 1] {
                let i = newRow[Int(a.rowIndex[p])]
                guard i >= 0 else { continue }
                rowIndex.append(i)
                values.append(a.values[p])
            }
            colStart[position + 1] = values.count
        }
        let mask = original.integerMask()
        var integerColumns: [Int32] = []
        for (position, origin) in columns.enumerated() where mask[Int(origin)] { integerColumns.append(Int32(position)) }
        let originalNames = original.names
        let keptColumns = columns
        let keptRows = rows
        let names = LPNames(
            lazyColumns: {
                let all = originalNames.columns
                return keptColumns.map { all[Int($0)] }
            },
            lazyRows: {
                let all = originalNames.rows
                return keptRows.map { all[Int($0)] }
            })
        let problem = CompiledLP(
            a: SparseCSC(
                rows: Int32(rows.count), cols: Int32(columns.count), colStart: colStart, rowIndex: rowIndex,
                values: values),
            c: columns.map { state.c[Int($0)] }, c0: state.c0, sense: original.sense,
            xl: columns.map { state.xl[Int($0)] }, xu: columns.map { state.xu[Int($0)] },
            rl: rows.map { state.rl[Int($0)] }, ru: rows.map { state.ru[Int($0)] },
            integerColumns: integerColumns, names: names, scaling: nil)
        return (problem, columns, rows)
    }
}

extension Presolve.Options {
    /// These options for a solve with the audits `audit`: with `.presolve` among them the
    /// run keeps its snapshots.
    package func auditing(_ audit: AuditOptions) -> Presolve.Options {
        guard audit.contains(.presolve) else { return self }
        var copy = self
        copy.keepsSnapshots = true
        return copy
    }
}
