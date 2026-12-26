
// MARK: - MPR-04: the duals of the equations the rule removed
//
// The statements are those of `verification/lean/DoubletonDuals.lean` (sections Y1 to Y9,
// cited by number), in the sign convention of `Presolve.expandDual`: d = c − Aᵀy, a column
// on its lower bound has d ≥ 0 and one on its upper bound d ≤ 0.
//
// With d'_k the reduced cost of the kept column in the problem after the step, every dual
// y_i of the removed equation gives `d_k − q·d_j = d'_k` and leaves every other reduced
// cost as it is (Y1). Two values of y_i are used:
//
//     first formula   y_i = (c_j − Σ_{r≠i} a_rj·y_r) / a_j     d_j = 0 and d_k = d'_k        (Y2)
//     second formula  y_i = (c_k − Σ_{r≠i} a_rk·y_r) / a_k     d_k = 0 and d_j = −d'_k / q   (Y3)
//
// The cost and the entries are the working ones the step recorded: an earlier substitution
// or an earlier free column singleton may have changed them, and a row that had left the
// problem by then is not among them.

extension Presolve {
    /// The doubleton steps that a reverse walk over the steps has not undone yet, and the
    /// duals of their equations while they wait (`expandDual`, and the basis expansion
    /// with duals).
    ///
    /// Why they are kept, and not written when the walk reaches the step: the steps undone
    /// in the walk read reduced costs from the costs and the columns of the problem as
    /// given (`singletonClaim`, `forcingDual`). A step recorded after a substitution reads
    /// a problem in which the kept column has the cost `c_k − q·c_j` and the entries
    /// `a_rk − q·a_rj`. With the first formula's dual on the removed equation, the reduced
    /// cost of the kept column in the problem as given is that reduced cost (Y2), and no
    /// other column has an entry in the equation. The first formula depends on the duals
    /// of the other rows of the removed column, so it is computed again whenever one of
    /// them is written (`wrote(row:_:)`): the equation's dual is then right at every
    /// moment of the walk, for every step that reads it, also where the removed column of
    /// one step has an entry in the equation of a later one. (Rule P6 has the same need
    /// and a dual that depends on its step alone: `writeFreeSingletonDuals(into:)`.)
    ///
    /// A problem without a doubleton step has nothing here: every call returns at once,
    /// and nothing is allocated.
    struct PendingDoubletons {
        /// The equation of each doubleton step, in the order the steps were recorded.
        private let rows: [Int]
        /// The record of each.
        private let records: [DoubletonRecord]
        /// For a row: the steps (indices into `rows`, ascending) whose removed column had
        /// an entry there when the step was recorded.
        private let readers: [Int: [Int]]
        /// Whether the costs count (`false` for a dual ray, as in `expandDual`).
        private let objective: Bool
        /// The steps `0..<pending` are not undone yet.
        private var pending: Int
        /// The steps to compute again, a heap with the latest step first, and which of
        /// them it holds.
        private var heap: [Int] = []
        private var queued: [Bool]

        /// O(steps + entries the doubleton steps recorded).
        init(steps: [Step], objective: Bool) {
            var rows: [Int] = []
            var records: [DoubletonRecord] = []
            var readers: [Int: [Int]] = [:]
            for step in steps {
                guard case .doubleton(let row, _, _, let record) = step else { continue }
                for entry in record.column where readers[entry.row]?.last != rows.count {
                    readers[entry.row, default: []].append(rows.count)
                }
                rows.append(row)
                records.append(record)
            }
            self.rows = rows
            self.records = records
            self.readers = readers
            self.objective = objective
            pending = rows.count
            queued = [Bool](repeating: false, count: rows.count)
        }

        /// The first formula for step `index` under the duals `y` (one per row of the
        /// problem as given): the dual of its equation that makes the reduced cost of the
        /// removed column 0. The terms are taken off in the order of the recorded column.
        /// O(entries of the recorded column).
        func firstFormula(_ index: Int, _ y: [Double]) -> Double {
            let record = records[index]
            var sum = objective ? record.cost : 0
            for entry in record.column { sum -= entry.coefficient * y[entry.row] }
            return sum / record.removedCoefficient
        }

        /// Writes the first formula's dual of every step into `y`, the latest step first:
        /// a recorded column holds rows that were active then, so among the equations of
        /// doubleton steps only those of later steps.
        mutating func start(_ y: inout [Double]) {
            var index = rows.count
            while index > 0 {
                index -= 1
                y[rows[index]] = firstFormula(index, y)
            }
        }

        /// The walk has written `y[row]`: the first formula of every waiting step that
        /// reads it is computed again, and where that changes the dual of the step's own
        /// equation, of the steps that read that one. Each step once per call, the latest
        /// first (a step reads only equations of later steps, so its turn comes after
        /// theirs). O(steps computed again × (their recorded entries + log steps)).
        mutating func wrote(row: Int, _ y: inout [Double]) {
            guard pending > 0, let first = readers[row] else { return }
            for index in first where index < pending { push(index) }
            while let index = pop() {
                let value = firstFormula(index, y)
                let target = rows[index]
                if value.bitPattern == y[target].bitPattern { continue }
                y[target] = value
                guard let next = readers[target] else { continue }
                for other in next where other < pending { push(other) }
            }
        }

        /// The walk has reached the latest waiting step: its equation's dual is now the
        /// walk's to decide, and is no longer computed again.
        mutating func leave() {
            if pending > 0 { pending -= 1 }
        }

        private mutating func push(_ index: Int) {
            if queued[index] { return }
            queued[index] = true
            heap.append(index)
            var child = heap.count - 1
            while child > 0 {
                let parent = (child - 1) / 2
                if heap[parent] >= heap[child] { break }
                heap.swapAt(parent, child)
                child = parent
            }
        }

        private mutating func pop() -> Int? {
            guard let top = heap.first else { return nil }
            let last = heap.removeLast()
            if !heap.isEmpty {
                heap[0] = last
                var parent = 0
                while true {
                    var largest = parent
                    let left = 2 * parent + 1
                    let right = left + 1
                    if left < heap.count && heap[left] > heap[largest] { largest = left }
                    if right < heap.count && heap[right] > heap[largest] { largest = right }
                    if largest == parent { break }
                    heap.swapAt(parent, largest)
                    parent = largest
                }
            }
            queued[top] = false
            return top
        }
    }
}
