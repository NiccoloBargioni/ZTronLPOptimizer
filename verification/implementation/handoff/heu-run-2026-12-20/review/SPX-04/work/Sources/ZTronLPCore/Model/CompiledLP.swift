// Compiled model (specification §5).
//
// `compile()` turns an `LPModel<V>` into an immutable `CompiledLP` that every engine consumes;
// the DSL types never reach an engine. The internal form is
//
//     min cᵀx + c₀   s.t.   r_l ≤ Ax ≤ r_u,   x_l ≤ x ≤ x_u,   x_j ∈ ℤ (j ∈ I)
//
// with maximization stored as minimization of −c and the sense remembered for reporting.

import Atomics

/// Row and column scale factors (§5.4). `A' = diag(rows)·A·diag(columns)`.
///
/// Every factor is a power of two, so scaling and unscaling introduce no rounding error.
public struct Scaling: Sendable, Hashable {
    public let rows: [Double]
    public let columns: [Double]

    public init(rows: [Double], columns: [Double]) {
        self.rows = rows
        self.columns = columns
    }

    /// True when every factor is exactly 1.
    public var isIdentity: Bool {
        rows.allSatisfy { $0 == 1 } && columns.allSatisfy { $0 == 1 }
    }
}

/// Column and row names, materialized lazily.
///
/// A model compiled from the DSL derives its names from `String(describing:)`, which is far
/// too slow to run for every variable of a large model that nobody exports. The names are
/// therefore produced on first use, once, and cached lock-free.
public struct LPNames: Sendable {
    private let storage: Storage

    /// Names known up front (MPS/LP readers).
    public init(columns: [String], rows: [String]) {
        let table = Table(columns: columns, rows: rows)
        storage = Storage { table }
    }

    /// Names computed on first use. Both closures must be deterministic.
    public init(
        lazyColumns: @escaping @Sendable () -> [String], lazyRows: @escaping @Sendable () -> [String]
    ) {
        storage = Storage { Table(columns: lazyColumns(), rows: lazyRows()) }
    }

    /// Default names `x1 … xn` and `c1 … cm`.
    public static func `default`(columns n: Int, rows m: Int) -> LPNames {
        LPNames(
            lazyColumns: { (0..<n).map { "x\($0 + 1)" } },
            lazyRows: { (0..<m).map { "c\($0 + 1)" } })
    }

    public var columns: [String] { storage.table.columns }
    public var rows: [String] { storage.table.rows }

    public func column(_ j: Int) -> String { storage.table.columns[j] }
    public func row(_ i: Int) -> String { storage.table.rows[i] }

    private final class Table: Sendable {
        let columns: [String]
        let rows: [String]
        init(columns: [String], rows: [String]) {
            self.columns = columns
            self.rows = rows
        }
    }

    private final class Storage: Sendable {
        let make: @Sendable () -> Table
        let cache = ManagedAtomicLazyReference<Table>()

        init(make: @escaping @Sendable () -> Table) {
            self.make = make
        }

        var table: Table {
            if let existing = cache.load() { return existing }
            // Two racing first readers may both build the table; one wins, both see the winner.
            return cache.storeIfNilThenLoad(make())
        }
    }
}

extension LPNames: Equatable {
    public static func == (lhs: LPNames, rhs: LPNames) -> Bool {
        lhs.storage === rhs.storage || (lhs.columns == rhs.columns && lhs.rows == rhs.rows)
    }
}

/// An immutable linear or mixed-integer linear program in the internal form.
public struct CompiledLP: Sendable, Equatable {
    /// Rows.
    public let m: Int
    /// Structural columns.
    public let n: Int
    /// `m × n`, column-major (simplex pricing, FTRAN gathers).
    public let a: SparseCSC
    /// `n × m`: the CSR view of A, built once (dual pivot rows, IPM AΘAᵀ).
    public let aT: SparseCSC
    /// Objective coefficients of the minimization form (negated for a maximization model).
    public let c: [Double]
    /// Objective constant of the minimization form.
    public let c0: Double
    /// The sense the model was written in; reported values use it.
    public let sense: ObjectiveSense
    public let xl: [Double]
    public let xu: [Double]
    public let rl: [Double]
    public let ru: [Double]
    /// Sorted indices of the integer columns.
    public let integerColumns: [Int32]
    /// Column and row names, materialized lazily.
    public let names: LPNames
    /// The scale factors applied to this problem, when it is the scaled working copy of
    /// another one (§5.4); `nil` for a problem as compiled or read.
    public let scaling: Scaling?
    /// What `impliedColumnBounds` computed, shared by the copies of this problem.
    let impliedColumnBoundsCache = ImpliedColumnBounds.Cache()

    public init(
        a: SparseCSC, c: [Double], c0: Double = 0, sense: ObjectiveSense = .minimize,
        xl: [Double], xu: [Double], rl: [Double], ru: [Double], integerColumns: [Int32] = [],
        names: LPNames? = nil, scaling: Scaling? = nil, transpose: SparseCSC? = nil
    ) {
        let m = Int(a.rows)
        let n = Int(a.cols)
        precondition(c.count == n && xl.count == n && xu.count == n, "column data must have n entries")
        precondition(rl.count == m && ru.count == m, "row data must have m entries")
        self.m = m
        self.n = n
        self.a = a
        self.aT = transpose ?? a.transposed()
        self.c = c
        self.c0 = c0
        self.sense = sense
        self.xl = xl
        self.xu = xu
        self.rl = rl
        self.ru = ru
        self.integerColumns = integerColumns
        self.names = names ?? .default(columns: n, rows: m)
        self.scaling = scaling
    }

    /// Stored entries of A.
    public var nnz: Int { a.nnz }

    /// True when at least one column is integer.
    public var hasIntegerColumns: Bool { !integerColumns.isEmpty }

    /// One flag per column: true for integer columns.
    public func integerMask() -> [Bool] {
        var mask = [Bool](repeating: false, count: n)
        for j in integerColumns { mask[Int(j)] = true }
        return mask
    }

    /// Converts a value of the internal minimization objective to the model's own sense.
    public func reportedObjective(_ internalValue: Double) -> Double {
        sense == .maximize ? -internalValue : internalValue
    }

    /// The internal (minimization) objective `cᵀx + c₀` at a point.
    public func internalObjective(at x: [Double]) -> Double {
        var total = c0
        for j in 0..<n { total += c[j] * x[j] }
        return total
    }

    /// The objective in the model's own sense at a point.
    public func objective(at x: [Double]) -> Double {
        reportedObjective(internalObjective(at: x))
    }

    /// Row activities `A·x`.
    public func rowActivity(_ x: [Double]) -> [Double] {
        a.multiply(x)
    }

    /// Row activities `A·x` as the record's measure reads them (specification v0.2 §4.3; the
    /// closing review of group STB-04, finding 2): each row is summed in a `CompensatedSum`,
    /// which keeps what each product and each addition rounds away, and is rounded once at the
    /// end. A plain sum (`rowActivity`) can be off by more than the row's rounding floor, and
    /// then reports a row that holds as missed, and one that is missed as met.
    ///
    /// In exact arithmetic the accumulation is the activity itself
    /// (`verification/lean/CompensatedRowActivity.lean`, `row_value_is_exact`), given that a
    /// two-sum and a fused multiply-add return what their rounding left out exactly, which holds
    /// in doubles away from overflow and underflow. The additions of the kept parts and the last
    /// sum do round; that this costs less than half a row's rounding floor is an assumption,
    /// measured against an exact sum in `ViolationTests`. Where the accumulated value is not
    /// finite (a term that is not, or a sum that overflows), the row's plain sum is returned, as
    /// `rowActivity` has it (`high_is_the_plain_sum`), so what is not finite is measured as
    /// before.
    package func compensatedRowActivity(at x: [Double]) -> [Double] {
        precondition(x.count == n, "dimension mismatch")
        var rows = [CompensatedSum](repeating: CompensatedSum(), count: m)
        for j in 0..<n {
            let xj = x[j]
            if xj == 0 { continue }
            for p in a.colStart[j]..<a.colStart[j + 1] {
                rows[Int(a.rowIndex[p])].add(a.values[p], times: xj)
            }
        }
        return rows.map { sum in
            let value = sum.value
            return value.isFinite ? value : sum.high
        }
    }

    /// The largest violation of a column bound and of a row bound at `x`, both ≥ 0. The row
    /// activities are `compensatedRowActivity(at:)`'s, right to the rows' rounding floors.
    ///
    /// A NaN is never ignored: a NaN coordinate of `x`, a NaN row activity (a NaN coordinate in
    /// the row, or `∞ − ∞`) or a NaN bound makes the corresponding component `+∞`, because a
    /// comparison with NaN establishes nothing.
    public func maxViolation(at x: [Double]) -> (bounds: Double, rows: Double) {
        var boundViolation = 0.0
        for j in 0..<n {
            boundViolation = Swift.max(boundViolation, xl[j] - x[j], x[j] - xu[j])
            if x[j].isNaN || xl[j].isNaN || xu[j].isNaN { boundViolation = .infinity }
        }
        var rowViolation = 0.0
        let activity = compensatedRowActivity(at: x)
        for i in 0..<m {
            rowViolation = Swift.max(rowViolation, rl[i] - activity[i], activity[i] - ru[i])
            if activity[i].isNaN || rl[i].isNaN || ru[i].isNaN { rowViolation = .infinity }
        }
        return (boundViolation, rowViolation)
    }

    /// The sum of the magnitudes of each row's terms at `x`, `Σ_j |a_ij·x_j|`, one per row: the
    /// size the simplex's relative feasibility rule and the rounding floor of a row are taken
    /// from. A row with no term has 0.
    package func rowTermMagnitudes(at x: [Double]) -> [Double] {
        precondition(x.count == n, "dimension mismatch")
        var sums = [Double](repeating: 0, count: m)
        for j in 0..<n {
            for p in a.colStart[j]..<a.colStart[j + 1] {
                sums[Int(a.rowIndex[p])] += Swift.abs(a.values[p] * x[j])
            }
        }
        return sums
    }

    /// The units in the last place of the sum of a row's term magnitudes that make the row's
    /// rounding floor (specification v0.2 §4.3, §4.9): 4. It protects the measure from reading
    /// rounding as a violation: a row's activity, summed from its terms, can be off by a few
    /// units in the last place of their magnitudes, and an excess under the floor is not taken
    /// for a property of the point.
    package static let roundingFloorUnits = CoreConstants.roundingFloorUnits

    /// The rounding floor of each row at `x` (specification v0.2 §4.3): four units in the last
    /// place of the sum of the magnitudes of the row's terms, `4·ulp(Σ_j |a_ij·x_j|)`.
    ///
    /// It is taken from the size of the terms, not from the activity: a row whose terms cancel
    /// has the floor of its terms. For a row with no term, or whose terms are all 0, it is
    /// four times the smallest positive double.
    public func roundingFloors(at x: [Double]) -> [Double] {
        rowTermMagnitudes(at: x).map { Self.roundingFloorUnits * $0.ulp }
    }

    /// A copy with different column bounds.
    public func withColumnBounds(xl: [Double], xu: [Double]) -> CompiledLP {
        CompiledLP(
            a: a, c: c, c0: c0, sense: sense, xl: xl, xu: xu, rl: rl, ru: ru,
            integerColumns: integerColumns, names: names, scaling: scaling, transpose: aT)
    }

    /// A copy with different row bounds.
    public func withRowBounds(rl: [Double], ru: [Double]) -> CompiledLP {
        CompiledLP(
            a: a, c: c, c0: c0, sense: sense, xl: xl, xu: xu, rl: rl, ru: ru,
            integerColumns: integerColumns, names: names, scaling: scaling, transpose: aT)
    }

    /// A copy with a different objective, given in the model's own sense.
    public func withObjective(_ coefficients: [Double], constant: Double = 0) -> CompiledLP {
        let flip = sense == .maximize
        return CompiledLP(
            a: a, c: flip ? coefficients.map { $0 == 0 ? 0 : -$0 } : coefficients,
            c0: flip ? (constant == 0 ? 0 : -constant) : constant, sense: sense, xl: xl, xu: xu,
            rl: rl, ru: ru, integerColumns: integerColumns, names: names, scaling: scaling,
            transpose: aT)
    }

    /// The LP relaxation: the same problem with no integer columns.
    public func relaxed() -> CompiledLP {
        CompiledLP(
            a: a, c: c, c0: c0, sense: sense, xl: xl, xu: xu, rl: rl, ru: ru, integerColumns: [],
            names: names, scaling: scaling, transpose: aT)
    }

    /// A copy with the given bound changes applied (`lower` / `upper` replace the bounds of
    /// each named column).
    public func applying(_ changes: [BoundChange]) -> CompiledLP {
        if changes.isEmpty { return self }
        var lower = xl
        var upper = xu
        for change in changes {
            lower[Int(change.column)] = change.lower
            upper[Int(change.column)] = change.upper
        }
        return withColumnBounds(xl: lower, xu: upper)
    }

    /// The problem with rows appended below the existing ones (specification v0.2 §6.4).
    ///
    /// Row `i` of `rows` becomes row `m + i` of the result and reads
    /// `lower ≤ Σₜ coefficients[t] · x[columns[t]] ≤ upper`; a side that does not bind is
    /// `-.infinity` or `.infinity`. The receiver is not changed.
    ///
    /// - The columns of a row may come in any order, and a row may have none. A column listed
    ///   more than once in a row gets the sum of its coefficients, added in the order given.
    ///   A coefficient that is exactly zero, given or as such a sum, is not stored (the
    ///   conventions of `SparseCSC.fromTriplets`), so `nnz` grows by the nonzero entries only.
    /// - Carried over as they are: costs, objective constant and sense, column bounds, integer
    ///   columns, column names, and the rows the receiver has, with their bounds and names.
    /// - Row names: the receiver's, then `names`, or `cut1 … cutk` without them. Names are not
    ///   made unique: the default ones start at `cut1` on every call and may repeat a name the
    ///   receiver already has, and given names are taken as they are. A caller that appends
    ///   more than once passes `names:`. Nothing in the package looks a row up by its name.
    /// - Names stay lazy; appending materializes none. The result's names hold on to the
    ///   receiver's, so a chain of appends keeps every earlier name table alive: one per
    ///   append in the chain, and appending to the original problem again starts over.
    /// - `scaling` is `nil` in the result, also when no row is given: the receiver's factors
    ///   say nothing about the new rows, and the result is a problem of its own. Rows appended
    ///   to a scaled working copy are taken to be in its scaled columns, and the result can no
    ///   longer be unscaled; the cut loop appends to the problem as compiled.
    /// - The transpose is rebuilt. The cost is O(z + m + n + entries given), with no sort.
    ///
    /// - Precondition: every index in a row's `columns` is in `0..<n`: an out-of-range column,
    ///   `n` or above or negative, stops the process, since rows are appended and columns are
    ///   not. `columns.count == coefficients.count` in every row. `names`, when given, has one
    ///   name per row. Every coefficient is finite; no bound is NaN, no `lower` is `+∞` and no
    ///   `upper` is `−∞` (what `compile()` requires of a constraint; `lower > upper` is allowed
    ///   and makes the problem infeasible). `m + rows.count` fits in `Int32`.
    public func appendingRows(
        _ rows: [(columns: [Int32], coefficients: [Double], lower: Double, upper: Double)],
        names: [String]? = nil
    ) -> CompiledLP {
        precondition(names == nil || names?.count == rows.count, "appendingRows: one name per appended row")
        if rows.isEmpty {
            return CompiledLP(
                a: a, c: c, c0: c0, sense: sense, xl: xl, xu: xu, rl: rl, ru: ru,
                integerColumns: integerColumns, names: self.names, scaling: nil, transpose: aT)
        }
        precondition(m + rows.count <= Int(Int32.max), "appendingRows: the row count must fit in Int32")
        for (i, row) in rows.enumerated() {
            precondition(
                row.columns.count == row.coefficients.count,
                "appendingRows: row \(i) has \(row.columns.count) columns and \(row.coefficients.count) coefficients")
            precondition(
                row.columns.allSatisfy { $0 >= 0 && Int($0) < n },
                "appendingRows: row \(i) names a column outside 0..<\(n)")
            precondition(
                row.coefficients.allSatisfy(\.isFinite), "appendingRows: row \(i) has a coefficient that is not finite")
            precondition(
                !row.lower.isNaN && !row.upper.isNaN && row.lower < .infinity && row.upper > -.infinity,
                "appendingRows: row \(i) has a bound that is NaN, a lower bound +∞ or an upper bound −∞")
        }
        let matrix = appendingEntries(of: rows)
        // Names stay lazy: the receiver's are read, and the default ones made, on first use.
        let base = self.names
        let count = rows.count
        let extended = LPNames(
            lazyColumns: { base.columns },
            lazyRows: { base.rows + (names ?? (1...count).map { "cut\($0)" }) })
        // The transpose is rebuilt from the new matrix (one counting pass), which also puts the
        // entries of an appended row in ascending column order whatever order they came in.
        return CompiledLP(
            a: matrix, c: c, c0: c0, sense: sense, xl: xl, xu: xu, rl: rl + rows.map(\.lower),
            ru: ru + rows.map(\.upper), integerColumns: integerColumns, names: extended,
            scaling: nil, transpose: matrix.transposed())
    }

    /// `a` with the entries of `rows` as rows `m …`, in O(z + n + new entries).
    ///
    /// Every appended entry has a row index above the ones its column holds, so it goes to the
    /// end of its column, and the entries are placed row by row: the columns stay sorted with
    /// no sort at all.
    private func appendingEntries(
        of rows: [(columns: [Int32], coefficients: [Double], lower: Double, upper: Double)]
    ) -> SparseCSC {
        // The new entries in row order, a column listed twice in one row summed into one.
        var entryColumn: [Int32] = []
        var entryRow: [Int32] = []
        var entryValue: [Double] = []
        var lastRow = [Int](repeating: -1, count: n)    // the last appended row with column j
        var slot = [Int](repeating: 0, count: n)        // where that row's entry of column j is
        for (i, row) in rows.enumerated() {
            for (t, column) in row.columns.enumerated() {
                let j = Int(column)
                if lastRow[j] == i {
                    entryValue[slot[j]] += row.coefficients[t]
                } else {
                    lastRow[j] = i
                    slot[j] = entryValue.count
                    entryColumn.append(column)
                    entryRow.append(Int32(m + i))
                    entryValue.append(row.coefficients[t])
                }
            }
        }
        // Exact zeros are not stored (as in `SparseCSC.fromTriplets`): count what is.
        var colStart = [Int](repeating: 0, count: n + 1)
        for p in entryValue.indices where entryValue[p] != 0 { colStart[Int(entryColumn[p]) + 1] += 1 }
        var added = 0
        for j in 0..<n {
            added += colStart[j + 1]
            colStart[j + 1] = a.colStart[j + 1] + added
        }
        var rowIndex = [Int32](repeating: 0, count: a.nnz + added)
        var values = [Double](repeating: 0, count: a.nnz + added)
        for j in 0..<n {
            var q = colStart[j]
            for p in a.range(ofColumn: j) {
                rowIndex[q] = a.rowIndex[p]
                values[q] = a.values[p]
                q += 1
            }
            slot[j] = q                                 // from here on: the next free place
        }
        for p in entryValue.indices where entryValue[p] != 0 {
            let j = Int(entryColumn[p])
            rowIndex[slot[j]] = entryRow[p]
            values[slot[j]] = entryValue[p]
            slot[j] += 1
        }
        return SparseCSC(
            rows: Int32(m + rows.count), cols: Int32(n), colStart: colStart, rowIndex: rowIndex,
            values: values)
    }
}

/// The result of compiling an `LPModel<V>`: the problem plus the maps between variables and
/// columns.
public struct CompiledModel<V: LPVariable>: Sendable {
    public let lp: CompiledLP
    /// Column index of each variable.
    public let column: [V: Int]
    /// The variable of each column.
    public let variableAt: [V]
    /// Row index of each named constraint that became a row.
    public let rowNamed: [String: Int]
    /// Named one-variable constraints that were lowered to bounds instead of rows (§5.3).
    public let lowered: [String: LoweredConstraint]
    /// Warnings produced by the compilation (dropped coefficients, …).
    public let diagnostics: [ModelDiagnostic]

    public init(
        lp: CompiledLP, column: [V: Int], variableAt: [V], rowNamed: [String: Int],
        lowered: [String: LoweredConstraint] = [:], diagnostics: [ModelDiagnostic] = []
    ) {
        self.lp = lp
        self.column = column
        self.variableAt = variableAt
        self.rowNamed = rowNamed
        self.lowered = lowered
        self.diagnostics = diagnostics
    }
}

/// A one-variable constraint `lower ≤ coefficient·x ≤ upper` that compilation turned into a
/// bound on `x`.
public struct LoweredConstraint: Sendable, Hashable {
    /// The column of `x`; −1 for a constraint with no variables at all.
    public let column: Int
    public let coefficient: Double
    public let lower: Double
    public let upper: Double

    public init(column: Int, coefficient: Double, lower: Double, upper: Double) {
        self.column = column
        self.coefficient = coefficient
        self.lower = lower
        self.upper = upper
    }
}
