// Dual proofs (specification v0.2 §8.9): the rows the search keeps from the node LPs it closed.

import ZTronLPCore
import ZTronLPNumerics

/// One row of the dual-proof pool, read as `Σ coefficients[t]·x[columns[t]] ≥ constant` over
/// the structural columns of the search problem (§8.9; row TRE-02.2).
///
/// **Form.** `columns` is strictly ascending and `coefficients[t]` belongs to `columns[t]`;
/// `fromRay(_:lp:)` stores no coefficient that is exactly zero.
struct DualProofRow: Sendable, Equatable {
    /// Structural columns, strictly ascending.
    var columns: [Int32]
    /// `coefficients[t]` multiplies `x[columns[t]]`; as many as `columns`.
    var coefficients: [Double]
    /// The right-hand side of the `≥`.
    var constant: Double
    /// False for the row of a Farkas ray, which holds as it stands. (True is for the rows of
    /// group TRE-03, which hold below a cutoff they read when they are used.)
    var usesCutoff: Bool
    /// The id of the node at which the row was last of use; the pool writes it.
    var lastActive: Int

    /// The row `(Aᵀy)·x ≥ Σ (y⁺·rl − y⁻·ru)` of the multipliers `y`, one for each row of `lp`:
    /// a positive multiplier takes its row's lower bound and a negative one its upper bound,
    /// the convention of `CompiledLP.farkasCheck`. `usesCutoff` is false and `lastActive` 0.
    ///
    /// **What the row is good for** (`verification/lean/DualProofs.lean`, `R1_row`): it holds
    /// at every point that satisfies the rows of `lp`, for any `y` for which it exists. No
    /// column bound enters and no certificate is asked for: whether `y` closes a box is
    /// `farkasCheck`'s question, and the caller's. With the cut rows of the search among the
    /// rows of `lp` the row holds at every integer-feasible point (`R3_with_cuts`), which is
    /// why `lp` has to be the problem the multipliers were computed on: a `y` that has not
    /// one entry for each row of `lp` gives no row (`R3b`: cut rows in the coefficients and
    /// not in the constant, or the other way round, give a row that cuts feasible points).
    ///
    /// **A multiplier on a bound the row has not** (`R1d_missing_bound`): no constant exists.
    /// One that is negligible, at most `CompiledLP.farkasNegligible` of the largest multiplier
    /// in absolute value, is set to zero first, in the coefficients and in the constant alike
    /// (the same rule and the same threshold as in `farkasCheck`, so that the row built is
    /// the row checked); any other gives `nil`. So does a multiplier that is not finite and a
    /// result that is not.
    ///
    /// **Arithmetic.** Each coefficient and the constant are compensated sums
    /// (`ZTronLPNumerics.CompensatedSum`), rounded once to a double: the stored row is the
    /// exact one up to about one unit in the last place of each number, and nothing here
    /// widens it for that. A coefficient that comes out exactly zero is not stored.
    /// O(nonzeros + m + n).
    static func fromRay(_ y: [Double], lp: CompiledLP) -> DualProofRow? {
        let (n, m) = (lp.n, lp.m)
        guard y.count == m else { return nil }
        var largest = 0.0
        for value in y {
            guard value.isFinite else { return nil }
            largest = Swift.max(largest, Swift.abs(value))
        }
        let negligible = CompiledLP.farkasNegligible * largest

        var used = y
        var constant = CompensatedSum()
        for i in 0..<m where y[i] != 0 {
            let bound = y[i] > 0 ? lp.rl[i] : lp.ru[i]
            guard bound.isFinite else {
                guard Swift.abs(y[i]) <= negligible else { return nil }
                used[i] = 0
                continue
            }
            constant.addProduct(y[i], bound)
        }
        guard constant.value.isFinite else { return nil }

        var columns: [Int32] = []
        var coefficients: [Double] = []
        for j in 0..<n {
            var sum = CompensatedSum()
            for p in lp.a.colStart[j]..<lp.a.colStart[j + 1] {
                sum.addProduct(lp.a.values[p], used[Int(lp.a.rowIndex[p])])
            }
            let coefficient = sum.value
            guard coefficient.isFinite else { return nil }
            if coefficient != 0 {
                columns.append(Int32(j))
                coefficients.append(coefficient)
            }
        }
        return DualProofRow(
            columns: columns, coefficients: coefficients, constant: constant.value, usesCutoff: false, lastActive: 0)
    }

    /// The row made fit for the pool, or `nil` when it is not kept (§8.9; row TRE-02.3). `n` is
    /// the number of structural columns of the search problem; `globalLower` and `globalUpper`
    /// hold one bound for each of them.
    ///
    /// 1. **Small terms leave** (the rule of row CUT-03.4). A coefficient below
    ///    `dualProofDropRatio` (1e-12) of the row's largest in absolute value is dropped, and
    ///    the constant falls by the largest value the term takes: `a·globalUpper[j]` for a
    ///    positive `a`, `a·globalLower[j]` for a negative one. The row without the term then
    ///    holds wherever the row held and the bound holds (`DualProofs.lean`, `R4_clean`).
    ///    Without that bound there is no such value and the result is `nil` (`R4b`); the
    ///    other end is not read, and with it the row would be wrong (`R4c`). The move is
    ///    rounded downward (`Cut.loweredBound`). A stored zero is no term and leaves without a
    ///    bound being read.
    /// 2. **Wide or dense rows are refused.** `nil` when more than
    ///    max(`dualProofSupportFloor`, n / `dualProofSupportDivisor`) = max(50, n/5) terms are
    ///    left, or when the largest coefficient left is more than `dualProofMaximumSpan` (1e8)
    ///    times the smallest: both a judgement on what a propagation is given, not a matter
    ///    of validity (`R8`: a row that is not kept loses nothing).
    /// 3. **The constant is relaxed** by `dualProofRelaxation`·(1 + |constant|) =
    ///    1e-9·(1 + |constant|), which keeps the row valid (`R4f_relax`) and pays for the
    ///    roundings of the sums that made it.
    ///
    /// `nil` also for a row that has a number that is not finite, for a row without a term
    /// and for bounds that do not reach a dropped column. `usesCutoff` and `lastActive` pass
    /// through.
    ///
    /// **Which bounds.** The result holds at the points at which the row held **and** the
    /// bounds read in step 1 hold. For a row of a ray, which holds at every feasible point
    /// (`usesCutoff == false`), they have to be bounds of every feasible point: the search
    /// problem's own, or tightened ones that were derived without the cutoff. A bound that
    /// holds only for points better than the incumbent gives a row that can fail at a
    /// feasible point, the incumbent itself among them (`R4d_cutoff_bounds_fail`).
    ///
    /// **Not kept.** The cleaned row is weaker than the row: it may no longer be violated on
    /// the box of the node whose ray it came from (`R4h_cleaned_may_not_close`).
    func cleaned(globalLower: [Double], globalUpper: [Double], n: Int) -> DualProofRow? {
        guard constant.isFinite, columns.count == coefficients.count else { return nil }
        var largest = 0.0
        for a in coefficients {
            guard a.isFinite else { return nil }
            largest = Swift.max(largest, Swift.abs(a))
        }
        guard largest > 0 else { return nil }
        let floor = BranchAndBoundConstants.dualProofDropRatio * largest

        var kept = DualProofRow(
            columns: [], coefficients: [], constant: constant, usesCutoff: usesCutoff, lastActive: lastActive)
        var smallest = largest
        for t in columns.indices {
            let a = coefficients[t]
            if a == 0 { continue }
            if Swift.abs(a) >= floor {
                kept.columns.append(columns[t])
                kept.coefficients.append(a)
                smallest = Swift.min(smallest, Swift.abs(a))
                continue
            }
            let j = Int(columns[t])
            guard j >= 0, j < globalLower.count, j < globalUpper.count else { return nil }
            let bound = a > 0 ? globalUpper[j] : globalLower[j]
            guard bound.isFinite else { return nil }
            kept.constant = Cut.loweredBound(kept.constant, dropping: a, at: bound)
        }
        guard kept.constant.isFinite else { return nil }
        let support = Swift.max(
            BranchAndBoundConstants.dualProofSupportFloor, n / BranchAndBoundConstants.dualProofSupportDivisor)
        guard kept.columns.count <= support else { return nil }
        guard largest <= BranchAndBoundConstants.dualProofMaximumSpan * smallest else { return nil }
        kept.constant -= BranchAndBoundConstants.dualProofRelaxation * (1 + Swift.abs(kept.constant))
        guard kept.constant.isFinite else { return nil }
        return kept
    }

    /// `Σ coefficients[t]·x[columns[t]]` at `x`, one value for each structural column: the row
    /// holds at `x` when this is at least `constant`. A plain sum in doubles.
    func activity(at x: [Double]) -> Double {
        var total = 0.0
        for t in columns.indices { total += coefficients[t] * x[Int(columns[t])] }
        return total
    }

    /// The largest activity over the box `lower ≤ x ≤ upper`: each term at the upper bound of
    /// its column for a positive coefficient and at the lower bound for a negative one. A
    /// plain sum in doubles, `+∞` where a term has no bound on that side. A box on which it
    /// is below `constant` holds no point of the row.
    func largestActivity(lower: [Double], upper: [Double]) -> Double {
        var total = 0.0
        for t in columns.indices {
            let a = coefficients[t]
            total += a * (a > 0 ? upper[Int(columns[t])] : lower[Int(columns[t])])
        }
        return total
    }
}

/// The dual-proof rows of one search (specification v0.2 §8.9; row TRE-02.4). A struct: the
/// `SearchTree` actor owns the one of its search, and a worker reads a copy.
struct DualProofPool: Sendable {
    /// The pool holds at most this many rows.
    let capacity: Int
    /// The rows, in slots that a row keeps for as long as it is held.
    private(set) var rows: [DualProofRow] = []
    /// How many times the set of rows has changed: one for every row taken. A mark of
    /// `markActive(ids:node:)` does not count, so that a worker's copy stays current while
    /// the rows are the same.
    private(set) var version = 0
    /// `ids[k]` names the row in slot `k`: the value of `version` when the row was taken,
    /// which no other row of this pool ever has. A worker says by these which rows of its
    /// copy were of use, and the pool finds them wherever they are by then, or not at all.
    private(set) var ids: [Int] = []

    init(capacity: Int = BranchAndBoundConstants.dualProofPoolCapacity) {
        self.capacity = capacity
    }

    /// `DualProofPool.idleLimit`: the nodes after which an idle row leaves (§8.9). Nothing
    /// reads it yet: the ageing is row TRE-03.5's.
    static let idleLimit = BranchAndBoundConstants.dualProofIdleLimit

    /// Adds `row`, found at node `node`, and returns whether the pool took it.
    ///
    /// - **Refused**, with nothing changed (not `version`, not the stored row's
    ///   `lastActive`): a row equal to a stored one (`equal`), a row with a number that is
    ///   not finite or with other than one coefficient for each column, and any row in a pool
    ///   without capacity.
    /// - **Taken**: the row is stored with `lastActive = node`, the node that found it. In a
    ///   pool that holds `capacity` rows it takes the slot of the row that has been idle
    ///   longest, the one with the smallest `lastActive` (of several, the lowest slot); every
    ///   other row keeps its slot. `version` rises by one.
    ///
    /// The pool does not ask whether a row is valid. Refusing or dropping a row loses
    /// nothing a search may rely on (`verification/lean/DualProofs.lean`, `R8_any_subset`).
    /// O(rows · terms) for the comparison.
    @discardableResult
    mutating func add(_ row: DualProofRow, node: Int) -> Bool {
        guard capacity > 0, row.columns.count == row.coefficients.count, row.constant.isFinite,
              row.coefficients.allSatisfy(\.isFinite)
        else { return false }
        if rows.contains(where: { Self.equal($0, row) }) { return false }
        var stored = row
        stored.lastActive = node
        version += 1
        if rows.count < capacity {
            rows.append(stored)
            ids.append(version)
        } else {
            var slot = 0
            for k in rows.indices where rows[k].lastActive < rows[slot].lastActive { slot = k }
            rows[slot] = stored
            ids[slot] = version
        }
        return true
    }

    /// Writes `node` as `lastActive` of the rows named by `active` (`ids`), the rows that
    /// closed node `node` or tightened a bound at it (row TRE-02.7). A row that has left the
    /// pool since is skipped; a mark never lowers `lastActive`. `version` stays.
    /// O(active · rows).
    mutating func markActive(ids active: [Int], node: Int) {
        for id in active {
            guard let slot = ids.firstIndex(of: id) else { continue }
            rows[slot].lastActive = Swift.max(rows[slot].lastActive, node)
        }
    }

    /// Whether `a` and `b` are one row for the pool: the same `usesCutoff`, the same columns,
    /// and, each row divided by its largest coefficient in absolute value, coefficients that
    /// differ by at most `dualProofDuplicateTolerance` (1e-9) and constants that differ by at
    /// most that times the larger of 1 and their sizes. A row times a positive factor is the
    /// same set of points and the same row here; the mirrored row is another. `lastActive` is
    /// not compared. Rows without a term are one row when their constants are equal.
    static func equal(_ a: DualProofRow, _ b: DualProofRow) -> Bool {
        guard a.usesCutoff == b.usesCutoff, a.columns == b.columns, a.coefficients.count == b.coefficients.count
        else { return false }
        func scale(_ row: DualProofRow) -> Double {
            row.coefficients.reduce(0) { Swift.max($0, Swift.abs($1)) }
        }
        let (sa, sb) = (scale(a), scale(b))
        guard sa > 0, sb > 0 else { return sa == sb && a.constant == b.constant }
        let tolerance = BranchAndBoundConstants.dualProofDuplicateTolerance
        for t in a.coefficients.indices {
            guard Swift.abs(a.coefficients[t] / sa - b.coefficients[t] / sb) <= tolerance else { return false }
        }
        let (ca, cb) = (a.constant / sa, b.constant / sb)
        return Swift.abs(ca - cb) <= tolerance * Swift.max(1, Swift.abs(ca), Swift.abs(cb))
    }
}
