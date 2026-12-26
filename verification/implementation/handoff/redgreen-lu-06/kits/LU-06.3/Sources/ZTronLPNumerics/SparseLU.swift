// Specification v0.2 §5.2: the sparse LU factorization of a simplex basis. Group LU-01 builds
// only the workspace the elimination will run on: the basis matrix B (the columns `basic` of
// [A −I]) copied into rows of (position, value) with, for each basis position, the rows that
// hold an entry in it. Group LU-02 adds the pivots that need no elimination (phase 1, the
// singletons) and the records every pivot writes: the pivot, its eta of L and its row of U.
// Group LU-03 adds the choice of a pivot in what the singletons leave (phase 2, the nucleus);
// it eliminates nothing. Group LU-04 adds the elimination step: the pivot row spread out by
// position, the multipliers, and the update of the other rows with its fill and its drops; and
// `factorize`, which alternates the two phases until every row is pivoted or no pivot is left.
// Group LU-05 adds the type's initializer from a basis, which keeps the factors in pivot
// order, and, step by step, the solves on them (§5.3). Group LU-06 adds what a basis that is
// not factored reports: the positions without a pivot and the rows still active. No engine
// uses the type yet.

import ZTronLPCore

/// The sparse LU factorization of an m × m basis matrix (§5.2) as its solves read it (§5.3):
/// the pivots in the order the elimination took them, each with its eta of L and its row of
/// U. The elimination runs on a `Workspace`; the factors are taken out of it and the rest of
/// it (the active matrix, the lists of the positions, the counts, the scatter and the queues)
/// is let go.
struct SparseLU: Sendable {
    /// The order of the basis matrix: the rows of the problem.
    let m: Int
    /// The pivots (i_t, j_t, u_t) in the order they were taken. After `init(basic:lp:…)`
    /// there are m of them, every row once and every basis position once.
    let pivots: [Workspace.Pivot]
    /// L in pivot order: `etas[t]` is the eta of `pivots[t]`: its row i_t and, for each row
    /// that held an entry in j_t at the pivot (a row pivoted later), the multiplier.
    let etas: [Workspace.Eta]
    /// U in pivot order: `uRows[t]` is the row of `pivots[t]` as it stood at the pivot: the
    /// pivot's own entry (u_t in j_t) and the row's entries in positions pivoted later, in
    /// the order the workspace stored them.
    let uRows: [[Workspace.Entry]]
    /// (nonzeros of L and U) / (nonzeros of B), as `Workspace.factorize` set it.
    let fillRatio: Double

    /// The factors of a workspace as they stand, in its pivot order. Nothing is asked of
    /// them: whether every row is pivoted is the question of `init(basic:lp:…)`.
    init(factors workspace: Workspace) {
        m = workspace.m
        pivots = workspace.pivots
        etas = workspace.lEtas
        uRows = workspace.uRows
        fillRatio = workspace.fillRatio
    }

    /// The active matrix of the elimination (§5.2, "Active matrix"): row i is a list of
    /// (basis position, value), and each basis position has the list of the rows that hold an
    /// entry in it (the pattern only).
    ///
    /// The invariant between two pivots (group LU-02; `expectConsistent` of the tests):
    /// - `rows[i]` holds the active entries of row i and nothing else: it is empty once row i
    ///   is pivoted (the row has moved to `uRows`), and an entry in a position that is pivoted
    ///   is removed from its row at once. So `denseMatrix()` is the active matrix, zero in
    ///   every pivoted row and position.
    /// - `rowCount[i] == rows[i].count`, and `colCount[p]` is the number of rows that hold an
    ///   entry in p; both are 0 for what is pivoted.
    /// - `positionRows[p]` is kept lazily: it names every row that holds an entry in p and
    ///   may name rows that are no longer active or that lost the entry. Whoever reads a
    ///   position passes over the first kind by `rowActive` and finds the second kind missing
    ///   in `rows`. Fill (group LU-04) appends the row to the list without a search, so a
    ///   row that the list still names after it lost its entry in p, and that gets an entry
    ///   in p again, is named twice. A second naming is not a second entry: a row holds at
    ///   most one entry in a position, the counts count entries, and every reader of a list
    ///   (`columnMax`, `choosePivot`, the eta of a pivot, the position singleton) reads the
    ///   row's one entry or finds it gone.
    /// - `pivots[t]`, `lEtas[t]` and `uRows[t]` belong together; `uRows[t]` holds the pivot's
    ///   own entry (`pivots[t].value` in `pivots[t].position`) among the row's others.
    /// - `scatter` and `scatterMark` are all zero and all false, and `scatterLoaded` is empty
    ///   (group LU-04): a row is loaded only inside an elimination step.
    struct Workspace: Sendable {
        /// One entry of a row: the basis position it stands in and its value.
        struct Entry: Sendable {
            var position: Int32
            var value: Double
        }

        /// The order of the matrix.
        let m: Int
        /// `rows[i]`: the entries of row i.
        var rows: [[Entry]]
        /// `positionRows[p]`: the rows that hold an entry in basis position p.
        var positionRows: [[Int32]]
        /// `rowCount[i]`: the active entries of row i.
        var rowCount: [Int]
        /// `colCount[p]`: the active entries of basis position p.
        var colCount: [Int]
        /// The largest magnitude of an entry of B; 0 for a matrix with no entry.
        var largest: Double

        /// One pivot of the elimination: its row, its basis position and the pivot value.
        struct Pivot: Sendable {
            var row: Int32
            var position: Int32
            var value: Double
        }

        /// One column of L: the pivot row and, for each other row that held an entry in the
        /// pivot's position, the multiplier (that entry divided by the pivot): `multipliers[s]`
        /// belongs to `rows[s]`.
        struct Eta: Sendable {
            var pivotRow: Int32
            var rows: [Int32]
            var multipliers: [Double]
        }

        /// The pivots taken so far, in the order they were taken.
        var pivots: [Pivot]
        /// `rowActive[i]`: row i has not been pivoted.
        var rowActive: [Bool]
        /// `positionActive[p]`: basis position p has not been pivoted.
        var positionActive: [Bool]
        /// L: `lEtas[t]` is the eta of `pivots[t]` (empty when the pivot eliminated nothing).
        var lEtas: [Eta]
        /// U: `uRows[t]` is the row of `pivots[t]` as it stood at the pivot: the pivot's own
        /// entry and the row's other active entries.
        var uRows: [[Entry]]
        /// The positions that may hold one active entry, in the order `runSingletons` takes
        /// them: what `seedSingletonQueues()` found, ascending, then what later pivots queued,
        /// in the order they queued it. An entry can be stale (its position pivoted meanwhile).
        var positionQueue: [Int32]
        /// The rows that may hold one active entry: as `positionQueue`.
        var rowQueue: [Int32]
        /// The pivot row of an elimination step spread out by basis position
        /// (`loadPivotRow`, group LU-04): `scatter[p]` is the value of the loaded row in
        /// position p, and 0 where it holds no entry. Sized m once, at the build.
        var scatter: [Double]
        /// `scatterMark[p]`: the loaded row holds an entry in position p (its value can be a
        /// stored zero). Sized m once, at the build.
        var scatterMark: [Bool]
        /// The positions that are loaded, each once, in the order of the row's entries: what
        /// `clearPivotRow()` walks, so that clearing costs the row and not m.
        var scatterLoaded: [Int32]
        /// (nonzeros of L and U) / (nonzeros of B) (§5.2), set by `factorize`: the
        /// multipliers of the etas and the entries of the U rows, each U row with its
        /// pivot's own entry, over the entries of B. It is 1 when no step fills, above 1
        /// with fill, and below 1 when entries cancel and are dropped; when `factorize`
        /// ends short of m pivots it counts the factors as far as they go. 1 before
        /// `factorize` runs, and for a matrix with no entry.
        var fillRatio: Double
        /// `factorize` has run on this workspace: a second call changes nothing.
        var factorized: Bool

        /// An m × m workspace with no entry.
        init(m: Int) {
            self.m = m
            fillRatio = 1
            factorized = false
            scatter = [Double](repeating: 0, count: m)
            scatterMark = [Bool](repeating: false, count: m)
            scatterLoaded = []
            positionQueue = []
            rowQueue = []
            pivots = []
            rowActive = [Bool](repeating: true, count: m)
            positionActive = [Bool](repeating: true, count: m)
            lEtas = []
            uRows = []
            rowCount = [Int](repeating: 0, count: m)
            colCount = [Int](repeating: 0, count: m)
            largest = 0
            rows = [[Entry]](repeating: [], count: m)
            positionRows = [[Int32]](repeating: [], count: m)
        }

        /// The basis matrix B: the columns `basic` of [A −I], `basic.count == m`.
        ///
        /// The positions are walked in ascending order and `lp.a` keeps the rows of a column
        /// sorted, so `rows[i]` is in ascending position and `positionRows[p]` in ascending
        /// row. A zero that `lp.a` stores is not an entry. A column that `basic` names twice
        /// is copied into both positions: the matrix is singular, and saying so is the
        /// elimination's work.
        init(basic: [Int32], lp: CompiledLP) {
            precondition(basic.count == lp.m, "the basis must have m columns")
            self.init(m: lp.m)
            let n = lp.n
            let a = lp.a
            for (p, column) in basic.enumerated() {
                let j = Int(column)
                if j >= n {
                    // A logical column of [A −I]: the single entry −1 in its own row.
                    let i = j - n
                    rows[i].append(Entry(position: Int32(p), value: -1))
                    positionRows[p].append(Int32(i))
                    continue
                }
                for k in a.colStart[j]..<a.colStart[j + 1] {
                    let value = a.values[k]
                    if value == 0 { continue }
                    let i = a.rowIndex[k]
                    rows[Int(i)].append(Entry(position: Int32(p), value: value))
                    positionRows[p].append(i)
                }
            }
            // Everything is active at the start: the counts are the lengths of the lists.
            for i in 0..<m {
                rowCount[i] = rows[i].count
                for entry in rows[i] { largest = max(largest, entry.value.magnitude) }
            }
            for p in 0..<m { colCount[p] = positionRows[p].count }
        }

        /// The matrix as dense rows: `denseMatrix()[i][p]` is the value of row i in basis
        /// position p, zero where the row has no entry. It reads `rows` alone, and `rows` holds
        /// the active entries alone (the invariant above): after pivots this is the active
        /// matrix. Entries of a row that name the same position add up. For tests.
        func denseMatrix() -> [[Double]] {
            var dense = [[Double]](repeating: [Double](repeating: 0, count: m), count: m)
            for i in 0..<m {
                for entry in rows[i] { dense[i][Int(entry.position)] += entry.value }
            }
            return dense
        }
    }
}

// MARK: - Phase 1: the singleton pivots (§5.2, group LU-02)

extension SparseLU.Workspace {
    /// Fills both queues from the counts: every active position with one active entry and
    /// every active row with one active entry, each list ascending. What the queues held
    /// before is replaced.
    mutating func seedSingletonQueues() {
        positionQueue.removeAll(keepingCapacity: true)
        rowQueue.removeAll(keepingCapacity: true)
        for p in 0..<m where positionActive[p] && colCount[p] == 1 { positionQueue.append(Int32(p)) }
        for i in 0..<m where rowActive[i] && rowCount[i] == 1 { rowQueue.append(Int32(i)) }
    }

    /// Whether an entry of this value may be a pivot: it is not zero (a pivot of value 0
    /// eliminates nothing and leaves a zero on the diagonal of U), its magnitude is not
    /// below `floor`, and it is finite. A NaN is not a pivot. Neither is an infinity (since
    /// group LU-04, whose update can overflow: a division by an infinite pivot would leave
    /// multipliers of 0 or NaN); so a position whose largest entry is infinite is not
    /// usable, and no entry is a pivot when `floor` is infinite or NaN.
    static func canBePivot(_ value: Double, floor: Double) -> Bool {
        let magnitude = value.magnitude
        return magnitude > 0 && magnitude >= floor && magnitude < .infinity
    }

    /// Pivots on the one active entry of position p (§5.2, phase 1): its row i goes to
    /// `uRows` as it stands (the pivot's entry and the row's other active entries, in the
    /// row's order), the eta is empty, i and p are no longer active, `colCount` falls by one
    /// along row i and the positions left with one entry are appended to `positionQueue`.
    /// No other row changes: there is no fill.
    ///
    /// Returns false, and changes nothing, when p is not an active position with
    /// `colCount == 1` or when its entry cannot be a pivot (`canBePivot`, with `floor` the
    /// smallest magnitude accepted): the position stays active for the pivot search.
    @discardableResult
    mutating func pivotPositionSingleton(_ p: Int32, floor: Double = 0) -> Bool {
        let position = Int(p)
        guard positionActive[position], colCount[position] == 1 else { return false }
        // The list of p is a pattern kept lazily: pass over the rows that are no longer
        // active and those that lost their entry in p.
        var found: (row: Int, slot: Int)?
        for k in positionRows[position] where rowActive[Int(k)] {
            if let slot = rows[Int(k)].firstIndex(where: { $0.position == p }) {
                found = (Int(k), slot)
                break
            }
        }
        guard let (row, slot) = found else { return false }
        let value = rows[row][slot].value
        guard Self.canBePivot(value, floor: floor) else { return false }
        pivots.append(Pivot(row: Int32(row), position: p, value: value))
        lEtas.append(Eta(pivotRow: Int32(row), rows: [], multipliers: []))
        rowActive[row] = false
        positionActive[position] = false
        for entry in rows[row] {
            let q = Int(entry.position)
            colCount[q] -= 1
            if colCount[q] == 1 && positionActive[q] { positionQueue.append(entry.position) }
        }
        uRows.append(rows[row])
        rows[row] = []
        rowCount[row] = 0
        return true
    }

    /// Pivots on the one active entry (p, v) of row i (§5.2, phase 1): every other active row
    /// k with an entry in p gets the multiplier `a_kp / v` in the eta and loses that entry at
    /// once (`rows[k]` and both counts; the list of p keeps naming it); the rows left with
    /// one entry are appended to `rowQueue`; the U row is the pivot alone; i and p are no
    /// longer active. No other entry changes. The pivot is taken whatever the other entries
    /// of p are: the threshold of the pivot search does not apply here, so a multiplier is
    /// not bounded. The multipliers stand in the order of the list of p.
    ///
    /// Returns false, and changes nothing, when i is not an active row with `rowCount == 1`
    /// or when its entry cannot be a pivot (`canBePivot`): the row stays active for the
    /// pivot search.
    @discardableResult
    mutating func pivotRowSingleton(_ i: Int32, floor: Double = 0) -> Bool {
        let row = Int(i)
        guard rowActive[row], rowCount[row] == 1, rows[row].count == 1 else { return false }
        let pivot = rows[row][0]
        guard positionActive[Int(pivot.position)], Self.canBePivot(pivot.value, floor: floor) else { return false }
        takePivot(row: row, slot: 0)
        // The rows left with one entry, in the order of the eta (the order of the list of p).
        for k in lEtas[lEtas.count - 1].rows where rowCount[Int(k)] == 1 { rowQueue.append(k) }
        return true
    }

    /// What a pivot on the entry in `slot` of the active row `row` does to the workspace,
    /// whatever the length of the row: all of a row singleton's pivot, and the first half of
    /// an elimination step (group LU-04), in one place. Every other active row k with an
    /// entry in the pivot's position p gets the multiplier `a_kp / v` in the eta, in the
    /// order of the list of p, and loses that entry at once (`rows[k]` and both counts; the
    /// list keeps naming it). The pivot and the eta are recorded; the row goes to `uRows` as
    /// it stands (the pivot's entry among the row's other active entries, in the row's
    /// order); the row and p are no longer active; `colCount` falls by one along the row and
    /// the row's own count is 0. It queues nothing: the caller does, once the counts are
    /// final. The caller has checked that the row and the position are active and that the
    /// entry can be a pivot.
    private mutating func takePivot(row: Int, slot: Int) {
        let pivot = rows[row][slot]
        let position = Int(pivot.position)
        var eta = Eta(pivotRow: Int32(row), rows: [], multipliers: [])
        for k in positionRows[position] where Int(k) != row && rowActive[Int(k)] {
            let other = Int(k)
            // The value is in the row: the list of p holds the pattern only. A row the
            // list names without an entry, or names a second time, has none to give.
            guard let held = rows[other].firstIndex(where: { $0.position == pivot.position }) else { continue }
            eta.rows.append(k)
            eta.multipliers.append(rows[other][held].value / pivot.value)
            rows[other].remove(at: held)
            rowCount[other] -= 1
            colCount[position] -= 1
        }
        pivots.append(Pivot(row: Int32(row), position: pivot.position, value: pivot.value))
        lEtas.append(eta)
        uRows.append(rows[row])
        rowActive[row] = false
        positionActive[position] = false
        for entry in rows[row] { colCount[Int(entry.position)] -= 1 }
        rows[row] = []
        rowCount[row] = 0
    }

    /// Drains both queues and returns the pivots taken (§5.2, phase 1). It does not seed
    /// them: `seedSingletonQueues()` is called once before the first run, and later pivots
    /// append what they leave with one entry.
    ///
    /// The order: while the position queue has an entry left, the next one is taken, before
    /// any row; each queue is taken in the order it was filled (the seeded part ascending,
    /// then what the pivots queued, in the order they queued it), so the pivots do not
    /// depend on anything but the workspace. An entry that is stale (its position or row no
    /// longer active, or no longer with one entry) is passed over, and so is a singleton
    /// whose entry is zero or below `singularityTolerance · largest` in magnitude: it stays
    /// active, with its count, for the pivot search. Both queues are empty at the end.
    mutating func runSingletons(
        singularityTolerance: Double = NumericsConstants.sparseLUSingularityTolerance
    ) -> Int {
        let floor = singularityTolerance * largest
        var taken = 0
        var nextPosition = 0
        var nextRow = 0
        while true {
            if nextPosition < positionQueue.count {
                let p = positionQueue[nextPosition]
                nextPosition += 1
                if pivotPositionSingleton(p, floor: floor) { taken += 1 }
            } else if nextRow < rowQueue.count {
                let i = rowQueue[nextRow]
                nextRow += 1
                if pivotRowSingleton(i, floor: floor) { taken += 1 }
            } else {
                break
            }
        }
        positionQueue.removeAll(keepingCapacity: true)
        rowQueue.removeAll(keepingCapacity: true)
        return taken
    }
}

// MARK: - Phase 2: the pivot search with a threshold (§5.2, group LU-03)

extension SparseLU.Workspace {
    /// The active positions with the fewest active entries, at most `limit` of them, by
    /// ascending count and, among equal counts, ascending index (§5.2, phase 2: "the four
    /// active positions with the fewest entries (ties to the lower index)").
    ///
    /// One pass over the positions: the `limit` best seen so far are kept in order, and a
    /// position enters only when its count is below the last one kept (a tie stays with the
    /// lower index, which was seen first). O(m · limit), no sort of the positions.
    ///
    /// An active position with no active entry is not among them: it can never be pivoted.
    /// Fewer than `limit` are returned when fewer are there; none for a `limit` below 1.
    ///
    /// With a `floor`, only the positions that can be pivoted are counted (§5.2,
    /// "Singularity"): those whose largest active entry (`columnMax`) is not zero and not
    /// below `floor` in magnitude (`canBePivot`). So the sparsest positions are the sparsest
    /// usable ones, and the list is empty only when no usable position is left. The largest
    /// entry is looked up only for a position that would enter the list by its count; at
    /// worst (the counts falling along the index, or many unusable positions) that is every
    /// active position once, each at the cost of its rows' lengths.
    func sparsestPositions(
        limit: Int = NumericsConstants.sparseLUSearchPositions, floor: Double? = nil
    ) -> [Int32] {
        guard limit > 0 else { return [] }
        var kept: [Int32] = []
        kept.reserveCapacity(limit)
        for p in 0..<m where positionActive[p] && colCount[p] > 0 {
            let count = colCount[p]
            if kept.count == limit && count >= colCount[Int(kept[limit - 1])] { continue }
            if let floor, !Self.canBePivot(columnMax(Int32(p)), floor: floor) { continue }
            if kept.count == limit { kept.removeLast() }
            var slot = kept.count
            while slot > 0 && colCount[Int(kept[slot - 1])] > count { slot -= 1 }
            kept.insert(Int32(p), at: slot)
        }
        return kept
    }
}

extension SparseLU.Workspace {
    /// The value of the active entry of row `row` in basis position `position`. `nil` when
    /// the row holds no entry there (it never had one, or lost it to a pivot or a drop,
    /// whatever the position's lazy list still names) and when the row or the position is no
    /// longer active, whatever the row's list still holds. A stored zero is an entry: its 0
    /// is returned. Of two entries of a row in one position the first would be returned.
    func entry(row: Int32, position: Int32) -> Double? {
        guard rowActive[Int(row)], positionActive[Int(position)] else { return nil }
        for held in rows[Int(row)] where held.position == position { return held.value }
        return nil
    }

    /// The largest magnitude among the active entries of position p: the entries of the
    /// active rows that still hold one in p (`entry(row:position:)`; the rows the lazy list
    /// names without an entry, and the rows no longer active, are passed over). 0 when the
    /// position has no active entry or is itself no longer active. A NaN is passed over: it
    /// is never the largest and hides no other entry.
    func columnMax(_ p: Int32) -> Double {
        var largestSeen = 0.0
        guard positionActive[Int(p)] else { return largestSeen }
        for k in positionRows[Int(p)] {
            guard let value = entry(row: k, position: p) else { continue }
            // A comparison with a NaN is false, so a NaN never replaces what is held.
            if value.magnitude > largestSeen { largestSeen = value.magnitude }
        }
        return largestSeen
    }
}

extension SparseLU.Workspace {
    /// The pivot of the next elimination step (§5.2, phase 2), or `nil` when there is none.
    /// It only chooses: the workspace does not change.
    ///
    /// Over the sparsest usable positions (`sparsestPositions(floor:)`: four of them), every
    /// active entry whose magnitude is at least `pivotThreshold` times the largest of its
    /// position (`columnMax`) is a candidate, and the candidate with the smallest Markowitz count
    /// `(rowCount − 1)·(colCount − 1)` wins: that count bounds the fill of the step, and the
    /// threshold bounds its multipliers by `1 / pivotThreshold`
    /// (`verification/lean/SparseLUElimination.lean`, E5 and E6). The largest entry of a
    /// position always passes a threshold of at most 1.
    ///
    /// Singularity (§5.2): with the floor `singularityTolerance · largest` (`largest` is the
    /// largest magnitude of B, fixed at the build), a position whose largest active entry is
    /// below the floor is not usable and is not one of the four: the search goes on to the
    /// next sparsest, so `nil` says that no usable position is left, never that the four
    /// sparsest happened to be unusable. An entry that cannot be a pivot (`canBePivot`: a
    /// stored zero, a NaN, an infinity, a magnitude below the floor) is never a candidate, whatever the
    /// threshold; the singleton phase refuses the same entries. A usable position always has
    /// a candidate: its largest entry.
    ///
    /// Among candidates of equal count the larger magnitude wins, then the lower row, then
    /// (two entries of one row) the lower position. The four keys order the candidates
    /// totally, so the choice does not depend on the order in which the positions, a
    /// position's list or a row's list are walked.
    func choosePivot(
        pivotThreshold: Double = NumericsConstants.sparseLUPivotThreshold, singularityTolerance: Double
    ) -> (row: Int32, position: Int32)? {
        let floor = singularityTolerance * largest
        var best: (row: Int32, position: Int32, count: Int, magnitude: Double)?
        for p in sparsestPositions(floor: floor) {
            let bar = pivotThreshold * columnMax(p)
            let others = colCount[Int(p)] - 1
            for k in positionRows[Int(p)] {
                // The list of p is lazy: `entry` is `nil` for a row that is no longer active
                // or that lost its entry in p.
                guard let value = entry(row: k, position: p) else { continue }
                let magnitude = value.magnitude
                guard Self.canBePivot(value, floor: floor), magnitude >= bar else { continue }
                let count = (rowCount[Int(k)] - 1) * others
                if let held = best {
                    let better: Bool
                    if count != held.count {
                        better = count < held.count
                    } else if magnitude != held.magnitude {
                        better = magnitude > held.magnitude
                    } else if k != held.row {
                        better = k < held.row
                    } else {
                        better = p < held.position
                    }
                    if !better { continue }
                }
                best = (k, p, count, magnitude)
            }
        }
        guard let best else { return nil }
        return (best.row, best.position)
    }
}

// MARK: - Elimination and fill (§5.2, group LU-04)

extension SparseLU.Workspace {
    /// Spreads the entries of row i over `scatter` and marks their positions: the pivot row
    /// of an elimination step, which the update of another row then reads by position. It
    /// walks the row's entries, never the m positions. What was loaded before is cleared
    /// first, so the arrays hold one row. A row that is pivoted holds no entry and loads
    /// nothing. Entries of the row that name one position add up, as in `denseMatrix()`,
    /// and the position is listed once (neither the build from a matrix without a doubled
    /// entry nor the elimination makes such a row).
    mutating func loadPivotRow(_ i: Int32) {
        clearPivotRow()
        for entry in rows[Int(i)] {
            let p = Int(entry.position)
            if !scatterMark[p] {
                scatterMark[p] = true
                scatterLoaded.append(entry.position)
            }
            scatter[p] += entry.value
        }
    }

    /// Puts both arrays back to zero and false by walking the positions that were loaded,
    /// not m. It changes nothing when no row is loaded.
    mutating func clearPivotRow() {
        for p in scatterLoaded {
            scatter[Int(p)] = 0
            scatterMark[Int(p)] = false
        }
        scatterLoaded.removeAll(keepingCapacity: true)
    }

    /// One elimination step on the pivot (row, position) (§5.2, "Elimination").
    ///
    /// The first half: the pivot is recorded, the row goes to `uRows` as it stands, every
    /// other active row k with an entry in the position gets the multiplier `a_kj / a_ij`
    /// in the eta and loses that entry, the row and the position are no longer active and
    /// the counts follow: `takePivot`, the code of a row singleton's pivot. So on a row with
    /// one entry the step is `pivotRowSingleton`, and on the one entry of a position it is
    /// `pivotPositionSingleton`, value for value
    /// (`verification/lean/SparseLUElimination.lean`, E4 and E3).
    ///
    /// The second half: row k ← row k − multiplier · row i for every row k of the eta
    /// (`subtractPivotRow`), read from the pivot row spread out by position
    /// (`loadPivotRow`, before the first half moves the row to U; cleared at the end). What
    /// is left active is the Schur complement, and every row of B is still its reduced row
    /// plus its multipliers times the U rows (E1). An entry changes only in a row of the eta
    /// and in a position where the pivot row holds an entry, and the step gains at most
    /// (rows of the eta) · (entries of the pivot row − 1) entries (E5). With a pivot the
    /// search chose, every multiplier is at most `1 / pivotThreshold` in magnitude (E6); the
    /// step itself does not ask for that.
    ///
    /// Drops: a value the second half computes whose magnitude is below `dropTolerance`
    /// (strictly; the tolerance is absolute), or that is exactly zero, is not kept
    /// (`isDropped`): an updated entry leaves its row with both counts, a fill is not
    /// appended. A dropped entry is an error of exactly its value in the row that the
    /// factors give back: they reconstruct B only up to the drops (E8 (c)).
    ///
    /// What the step leaves with one entry is queued for the singleton phase: the positions
    /// of the pivot row, in the row's order, then the rows of the eta, in its order. The
    /// counts are read at the end of the step, after the fill and the drops. A row or a
    /// position left with no entry stays active and is not queued: the matrix is singular
    /// (E8 (a)), or the drops made it so.
    ///
    /// Returns false, and changes nothing, when the row or the position is no longer
    /// active, when the row holds no entry in the position, and when that entry cannot be a
    /// pivot as the singleton pivots judge it (`canBePivot`: a stored zero, which
    /// eliminates nothing (E8 (d)); a NaN; a magnitude below `floor`).
    @discardableResult
    mutating func eliminate(
        row i: Int32, position j: Int32, floor: Double = 0,
        dropTolerance: Double = NumericsConstants.sparseLUDropTolerance
    ) -> Bool {
        let row = Int(i)
        guard rowActive[row], positionActive[Int(j)] else { return false }
        guard let slot = rows[row].firstIndex(where: { $0.position == j }) else { return false }
        guard Self.canBePivot(rows[row][slot].value, floor: floor) else { return false }
        // The pivot row by position, read before the first half moves it to U.
        loadPivotRow(i)
        takePivot(row: row, slot: slot)
        let t = pivots.count - 1
        let eta = lEtas[t]
        for (k, multiplier) in zip(eta.rows, eta.multipliers) {
            subtractPivotRow(from: Int(k), multiplier: multiplier, pivotPosition: j, dropTolerance: dropTolerance)
        }
        // The counts are final: what the step leaves with one entry.
        for entry in uRows[t] where positionActive[Int(entry.position)] && colCount[Int(entry.position)] == 1 {
            positionQueue.append(entry.position)
        }
        for k in eta.rows where rowCount[Int(k)] == 1 { rowQueue.append(k) }
        clearPivotRow()
        return true
    }

    /// Row k ← row k − multiplier · (the loaded pivot row), over the positions of the pivot
    /// row other than the pivot's own, where row k holds no entry any more. An entry that
    /// row k holds in such a position changes in place and keeps its slot. Where row k
    /// holds none, the product is fill: it is appended to the row, in the order of the pivot
    /// row's entries, and k to the position's list, with both counts. The list is not
    /// searched first: see the invariant on `Workspace` for a row it already names.
    ///
    /// A value the step computes that is dropped (`isDropped`) is not kept: an updated entry
    /// is taken out of the row, the entries after it moving up in their order, with both
    /// counts (the position's list keeps naming the row); a product that would be fill is
    /// not appended. An entry of row k in a position where the pivot row holds none is not
    /// computed and is not looked at, whatever its size.
    ///
    /// The marks tell fill from an update: the mark of a position is taken off when row k
    /// is found to hold an entry there, so what is still marked after the walk over row k
    /// is fill, and the walk over the loaded positions puts every mark back. The cost is
    /// the length of row k plus the length of the pivot row.
    private mutating func subtractPivotRow(
        from k: Int, multiplier: Double, pivotPosition: Int32, dropTolerance: Double
    ) {
        var kept = 0
        for slot in rows[k].indices {
            var entry = rows[k][slot]
            let p = Int(entry.position)
            if scatterMark[p] {
                scatterMark[p] = false
                entry.value -= multiplier * scatter[p]
                if Self.isDropped(entry.value, dropTolerance: dropTolerance) {
                    rowCount[k] -= 1
                    colCount[p] -= 1
                    continue
                }
            }
            rows[k][kept] = entry
            kept += 1
        }
        rows[k].removeLast(rows[k].count - kept)
        for q in scatterLoaded {
            let p = Int(q)
            guard scatterMark[p] else {
                scatterMark[p] = true
                continue
            }
            if q == pivotPosition { continue }
            let value = -multiplier * scatter[p]
            if Self.isDropped(value, dropTolerance: dropTolerance) { continue }
            rows[k].append(Entry(position: q, value: value))
            positionRows[p].append(Int32(k))
            rowCount[k] += 1
            colCount[p] += 1
        }
    }

    /// Whether a value that an elimination step computes is left out of the active matrix
    /// (§5.2: "entries below `dropTolerance` dropped"): its magnitude is below the
    /// tolerance, strictly, or it is exactly zero, whatever the tolerance (also 0): an
    /// update that cancels exactly leaves no stored zero, as the build keeps none. The
    /// tolerance is absolute. A NaN and an infinity are not dropped: they stay in the row,
    /// where the pivot search passes over them.
    static func isDropped(_ value: Double, dropTolerance: Double) -> Bool {
        value == 0 || value.magnitude < dropTolerance
    }

    /// The whole factorization of B (§5.2). The singleton queues are seeded; then the
    /// singleton phase (`runSingletons`, with this call's tolerance) alternates with one
    /// step of the nucleus (`choosePivot`, then `eliminate` on its choice, which queues the
    /// singletons the step leaves) until every row is pivoted or no pivot is left. Returns
    /// the number of pivots, `pivots.count`: m when B is factored. Fewer than m says that
    /// what is left active has no usable position (§5.2, "Singularity"): by the matrix, by
    /// what the drops left of it, or because entries are not finite (an update that
    /// overflowed, a NaN: neither is ever a pivot, and nothing traps). Which positions and
    /// rows are left is what `unpivoted()` says (group LU-06).
    ///
    /// The floor of a pivot is `singularityTolerance · largest` in both phases and in the
    /// step; the step refuses nothing the search chose, and the loop ends if it ever did.
    /// `fillRatio` is set at the end.
    ///
    /// The call runs once: on a workspace it has already run on, it returns `pivots.count`
    /// and changes nothing, whatever its arguments. Singleton pivots taken before the call
    /// are counted, in the result and in the fill ratio.
    ///
    /// The factors do not depend on the order of the entries inside a row or of the rows
    /// inside a position's list: the same pivots, multipliers and U rows, value for value.
    /// The order in which the singleton phase takes its pivots follows the lists, and so
    /// does the order inside an eta or a U row.
    mutating func factorize(pivotThreshold: Double, dropTolerance: Double, singularityTolerance: Double) -> Int {
        guard !factorized else { return pivots.count }
        factorized = true
        // Nothing is gained or lost before the first elimination step: the nonzeros of B
        // are the active entries and what singleton pivots taken before this call moved
        // to the factors.
        let basisNonzeros = rowCount.reduce(0, +) + factorEntries
        let floor = singularityTolerance * largest
        seedSingletonQueues()
        while true {
            _ = runSingletons(singularityTolerance: singularityTolerance)
            guard pivots.count < m,
                let next = choosePivot(pivotThreshold: pivotThreshold, singularityTolerance: singularityTolerance),
                eliminate(row: next.row, position: next.position, floor: floor, dropTolerance: dropTolerance)
            else { break }
        }
        fillRatio = basisNonzeros > 0 ? Double(factorEntries) / Double(basisNonzeros) : 1
        return pivots.count
    }

    /// The nonzeros of L and U as they are stored: the multipliers of the etas and the
    /// entries of the U rows, each U row with its pivot's own entry.
    private var factorEntries: Int {
        lEtas.reduce(0) { $0 + $1.multipliers.count } + uRows.reduce(0) { $0 + $1.count }
    }
}

// MARK: - Singular bases (§5.2, "Singularity", group LU-06)

extension SparseLU.Workspace {
    /// What the pivots taken so far leave over: the basis positions without a pivot and the
    /// rows still active, each in ascending order, `positions[k]` paired with `rows[k]`:
    /// the two lists of `NumericalError.singular(positions:rows:)`, the position to give up
    /// and the row whose logical column is to take its place.
    ///
    /// Both lists are read from the flags. `positionActive` and `rowActive` are cleared
    /// only by a pivot (`pivotPositionSingleton` and `takePivot`, which every other pivot
    /// goes through), and each pivot clears one flag of each kind that was set. So a
    /// position is active exactly when no pivot names it, a row likewise, and each list has
    /// `m − pivots.count` entries (`verification/lean/SparseLUSolves.lean`, S6 (a)):
    /// everything before `factorize`, nothing after a complete one, and as many rows as
    /// positions at any exit short of m, whatever cut the run short (the matrix, the
    /// singularity tolerance, a drop, an entry that is not finite).
    ///
    /// The pairing is by rank in the two ascending lists; it reads nothing else. What makes
    /// it a repair is that every row named is ACTIVE: the logical of an active row in a
    /// position without a pivot keeps every pivot taken and adds one (S6 (b), proved for one
    /// replaced position), and the logical of a pivoted row can leave the basis singular
    /// (S8 (c)). The lists say what the elimination left, not why: when the floor of §5.2
    /// refused the pivots of an invertible basis, the positions named are columns of an
    /// invertible basis.
    ///
    /// As many rows as positions is a precondition. No pivot function can break it; flags
    /// written by hand can, and lists of two lengths cannot be paired. O(m); the workspace
    /// does not change.
    func unpivoted() -> (positions: [Int32], rows: [Int32]) {
        var positions: [Int32] = []
        var rows: [Int32] = []
        for p in 0..<m where positionActive[p] { positions.append(Int32(p)) }
        for i in 0..<m where rowActive[i] { rows.append(Int32(i)) }
        precondition(positions.count == rows.count, "as many active rows as positions without a pivot")
        return (positions, rows)
    }
}

// MARK: - The factors in solve order and the solves (§5.3, group LU-05)

extension SparseLU {
    /// The order alone, with no pivot: what group LU-01 built, and its test still reads.
    /// These are the factors of no matrix.
    init(m: Int) {
        self.init(factors: Workspace(m: m))
    }

    /// Factors the basis matrix B, the columns `basic` of [A −I] (`basic.count == m`, a
    /// precondition, as for `DenseLUBasis`): the workspace of B is built, `factorize` runs on
    /// it with the three arguments (their defaults are §5.2's 0.1, 1e-14 and 1e-11), and the
    /// pivots, the etas, the U rows and the fill ratio are kept in the order the pivots were
    /// taken. The arrays move out of the workspace; no entry is copied.
    ///
    /// When `factorize` ends short of m pivots it throws
    /// `NumericalError.singular(positions:rows:)` with what the workspace leaves
    /// (`Workspace.unpivoted()`): the basis positions without a pivot and the rows still
    /// active, each ascending, as many of one as of the other and at least one of each,
    /// `positions[k]` paired with `rows[k]`. The logical column of a reported row in the
    /// position paired with it is the repair: every row reported is active, which is what
    /// the repair needs (`verification/lean/SparseLUSolves.lean`, S6 (b), proved for one
    /// replaced position, and S8 (c)). Which of two equal columns is reported is the pivot
    /// order's choice, and so are the rows: `DenseLUBasis` reports the same basis in its own
    /// order (the later of two equal columns; its rows are not ascending).
    ///
    /// The throw says that the elimination found no further pivot, not that B is singular:
    /// B is singular, or the drops made what was left of it so, or an entry was not finite
    /// (an overflow), or no entry passed `pivotThreshold` (above 1, or not a number), or the
    /// floor `singularityTolerance` times the largest entry of B refused pivots an
    /// invertible basis needs (the −1 of a logical beside an entry above 1e11, S8 (b)); the
    /// report then names columns of an invertible basis. So what is kept always has m
    /// pivots, every row once and every position once, and no pivot value is zero or not
    /// finite (`Workspace.canBePivot`).
    init(
        basic: [Int32], lp: CompiledLP,
        pivotThreshold: Double = NumericsConstants.sparseLUPivotThreshold,
        dropTolerance: Double = NumericsConstants.sparseLUDropTolerance,
        singularityTolerance: Double = NumericsConstants.sparseLUSingularityTolerance
    ) throws(NumericalError) {
        var workspace = Workspace(basic: basic, lp: lp)
        let count = workspace.factorize(
            pivotThreshold: pivotThreshold, dropTolerance: dropTolerance, singularityTolerance: singularityTolerance)
        guard count == workspace.m else {
            let left = workspace.unpivoted()
            throw .singular(positions: left.positions, rows: left.rows)
        }
        self.init(factors: workspace)
    }

    /// The L part of `ftran` (§5.3): solves L·y = b in place, b and y indexed by row. For
    /// t = 1…m, in the order of the pivots, `y[k] −= l_k · y[i_t]` over the eta of t: the
    /// column sweep, which is the forward substitution
    /// (`verification/lean/SparseLUSolves.lean`, S1, in the identity pivot order; in the
    /// order of the pivots it is the same sweep on the rows relabelled, since an eta names
    /// only rows pivoted after its own, and the tests carry that).
    ///
    /// Every eta is applied, also for a `y[i_t]` of zero: passing over it could change the
    /// sign of a zero (−0 − (−l · 0) is +0) and would hide the NaN of 0 · ∞. A row is in an
    /// eta once, so the order inside an eta does not reach the result. Nothing traps on a
    /// NaN or an infinity. The length must be m (a precondition, as in `DenseLU.solve`).
    ///
    /// Not part of what a caller of the factorization uses: `ftran` calls it. It is
    /// internal, not private, so that its own test can.
    func solveL(_ y: inout [Double]) {
        precondition(y.count == m, "dimension mismatch")
        for eta in etas {
            let pivotValue = y[Int(eta.pivotRow)]
            for (k, multiplier) in zip(eta.rows, eta.multipliers) { y[Int(k)] -= multiplier * pivotValue }
        }
    }

    /// Solves B·x = b in place (§5.3): `rhs` holds b indexed by row when the call begins and
    /// x indexed by basis position when it ends.
    ///
    /// First the L part (`solveL`): y, by row, in `rhs`. Then, for t = m…1,
    /// `x[j_t] = (y[i_t] − Σ v · x[j]) / u_t` over the entries (j, v) of U row t other than
    /// the pivot's own: every such j was pivoted after t, so its x is final. With B = L·U
    /// and every pivot nonzero the result is the solution of B·x = b, and the only one
    /// (`verification/lean/SparseLUSolves.lean`, S2 and S3, in the identity pivot order; in
    /// the general order on the example of S5 (a), and by the tests against the dense
    /// solve); up to the rounding and to what the elimination dropped (S8 (d)).
    ///
    /// y is read by row and x written by position, and a row and a position with the same
    /// index belong to different pivots, so x is built in a vector of its own (m zeros,
    /// allocated by each call) and takes the place of `rhs` at the end.
    ///
    /// u_t is `pivots[t].value`; the entry that U row t holds in j_t is passed over. A
    /// pivot value of zero is skipped: nothing is divided and x[j_t] stays 0. That guards
    /// the division and solves nothing (S8 (a)); no pivot is zero after `init(basic:lp:…)`,
    /// so only factors put together by hand reach it. The sum runs in the order U row t is
    /// stored: another order can change the last bits of the result. Nothing traps on a NaN
    /// or an infinity. The length must be m (a precondition, as in `DenseLU.solve`).
    func ftran(_ rhs: inout [Double]) {
        solveL(&rhs)
        var x = [Double](repeating: 0, count: m)
        for t in pivots.indices.reversed() {
            let pivot = pivots[t]
            if pivot.value == 0 { continue }
            var remainder = rhs[Int(pivot.row)]
            for entry in uRows[t] where entry.position != pivot.position {
                remainder -= entry.value * x[Int(entry.position)]
            }
            x[Int(pivot.position)] = remainder / pivot.value
        }
        swap(&rhs, &x)
    }

    /// The Uᵀ part of `btran` (§5.3): solves Uᵀ·v = c, with c indexed by basis position and
    /// the result by row. For t = 1…m, in the order of the pivots: `v_t = c[j_t] / u_t`,
    /// then `c[j] −= v · v_t` over the entries (j, v) of U row t other than the pivot's own
    /// (every such j is pivoted after t, so its c is still to be read), and `w[i_t] = v_t`
    /// (`verification/lean/SparseLUSolves.lean`, S4, first loop, in the identity pivot
    /// order; in the general order on the example of S5 (a) and by the tests).
    ///
    /// What is kept where: v_t goes into the vector that is returned, by the row of its
    /// pivot (m zeros, allocated by each call); `c` is the working vector and is left
    /// reduced: `c[j_t]` holds the value that v_t was divided from, u_t · v_t up to the
    /// rounding. (The Lean model, in the identity order, keeps v_t in `c[t]` itself; here
    /// c is by position and the result by row, so they are two vectors.)
    ///
    /// u_t is `pivots[t].value`. A pivot value of zero is skipped: its v_t stays 0 and its
    /// row takes nothing from c (only factors put together by hand have one). A position
    /// is in a U row once, so the order inside a U row does not reach the result. Nothing
    /// traps on a NaN or an infinity. The length must be m (a precondition).
    ///
    /// Not part of what a caller of the factorization uses: `btran` calls it. It is
    /// internal, not private, so that its own test can.
    func solveUTranspose(_ c: inout [Double]) -> [Double] {
        precondition(c.count == m, "dimension mismatch")
        var w = [Double](repeating: 0, count: m)
        for t in pivots.indices {
            let pivot = pivots[t]
            if pivot.value == 0 { continue }
            let v = c[Int(pivot.position)] / pivot.value
            for entry in uRows[t] where entry.position != pivot.position {
                c[Int(entry.position)] -= entry.value * v
            }
            w[Int(pivot.row)] = v
        }
        return w
    }

    /// Solves Bᵀ·w = c in place (§5.3): `rhs` holds c indexed by basis position when the
    /// call begins and w indexed by row when it ends.
    ///
    /// First the Uᵀ part (`solveUTranspose`): v, by row, in a vector of its own (the one
    /// allocation of the call; `rhs` is its working vector). Then, for t = m…1,
    /// `w[i_t] −= Σ l_k · w[k]` over the eta of t: every such k was pivoted after t, so its
    /// w is final. With B = L·U and every pivot nonzero the result is the solution of
    /// Bᵀ·w = c (`verification/lean/SparseLUSolves.lean`, S4, in the identity pivot order;
    /// in the general order on the example of S5 (a), and by the tests against the dense
    /// solve on the transpose); up to the rounding and to what the elimination dropped.
    /// The vector of w then takes the place of `rhs`.
    ///
    /// A pivot value of zero is skipped by the Uᵀ part; the second loop runs over every
    /// eta. The sum runs in the order the eta is stored: another order can change the last
    /// bits of the result; the order inside a U row changes nothing. Nothing traps on a NaN
    /// or an infinity. The length must be m (a precondition, as in `DenseLU.solve`).
    func btran(_ rhs: inout [Double]) {
        var w = solveUTranspose(&rhs)
        for eta in etas.reversed() {
            let row = Int(eta.pivotRow)
            var remainder = w[row]
            for (k, multiplier) in zip(eta.rows, eta.multipliers) { remainder -= multiplier * w[Int(k)] }
            w[row] = remainder
        }
        swap(&rhs, &w)
    }
}
