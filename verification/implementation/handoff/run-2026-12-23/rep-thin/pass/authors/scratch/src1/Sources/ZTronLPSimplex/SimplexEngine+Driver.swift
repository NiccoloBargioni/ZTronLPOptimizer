// Warm and hot starts (specification §7.4) and the driver that sequences the two methods,
// dual phase 1 and the perturbation clean-up (§7.2, §7.3).

import ZTronLPCore
import ZTronLPNumerics

extension SimplexEngine {
    // MARK: - Warm starts

    /// Restores the true bounds and costs if an earlier run was interrupted while a
    /// perturbation, the artificial bounds of dual phase 1 or the boxes of its subproblem
    /// (`installPhaseOneBounds`) were in place.
    mutating func restoreTrueData() {
        if boundsPerturbed || artificialBounds || phaseOneBounds {
            for j in 0..<total {
                lower[j] = trueLower[j]
                upper[j] = trueUpper[j]
            }
            for j in 0..<total where pos[j] < 0 {
                status[j] = nonbasicStatus(j, preferred: status[j])
                placeNonbasic(j)
            }
            boundsPerturbed = false
            artificialBounds = false
            phaseOneBounds = false
            rebuildHash()
        }
        if costsPerturbed {
            cost = trueCost
            costsPerturbed = false
        }
    }

    /// Takes a face off when the pass on it was left by a stop or a failure: the bounds go back
    /// to the problem's, and the basic values are those of the nonbasic ones as they are then.
    /// A column the face held on one of its own bounds stays where it is.
    mutating func leaveFace() {
        resetBoundsToProblem()
        if hasFactor { computePrimals() }
    }

    /// Puts every column back on the bounds of the engine's problem.
    mutating func resetBoundsToProblem() {
        guard !modifiedColumns.isEmpty else { return }
        for column in modifiedColumns {
            let j = Int(column)
            isModified[j] = false
            let lo = j < n ? lp.xl[j] : lp.rl[j - n]
            let up = j < n ? lp.xu[j] : lp.ru[j - n]
            trueLower[j] = lo
            trueUpper[j] = up
            lower[j] = lo
            upper[j] = up
            if pos[j] < 0 {
                let before = status[j]
                let after = nonbasicStatus(j, preferred: before)
                if before == .atUpper { basisHash ^= upperToken(j) }
                status[j] = after
                if after == .atUpper { basisHash ^= upperToken(j) }
                placeNonbasic(j)
            }
        }
        modifiedColumns.removeAll(keepingCapacity: true)
    }

    /// Whether the engine holds a factorization and its basic columns are exactly the columns
    /// `parent` marks basic: the condition under which a node can start from `parent` on the
    /// factorization the engine has (specification v0.2 §5.11). The order in which `parent`
    /// lists its basic columns and the statuses of its nonbasic ones play no part; a basis
    /// whose statuses do not number the engine's n + m columns is not held. One pass over the
    /// n + m columns.
    func holdsBasicSet(of parent: Basis) -> Bool {
        guard hasFactor, parent.status.count == total else { return false }
        for j in 0..<total where (pos[j] >= 0) != (parent.status[j] == .basic) { return false }
        return true
    }

    /// The start of a node on the factorization the engine holds (specification v0.2 §5.11),
    /// for a `parent` whose basic set the engine holds (`holdsBasicSet(of:)`). `head`, `pos`,
    /// the factorization with its updates and a residual check that is due stay as they are
    /// (`residualCheckDue`): the basis matrix of the parent is the one that is factored, in
    /// the engine's order of its columns, which `parent.basic` need not share and which is not
    /// read. Every nonbasic column takes the status `parent` gives it, as far as its working
    /// bounds allow (`nonbasicStatus`), and the value that goes with it, as `loadBasis` does;
    /// `basisHash` is rebuilt. The basic values, the duals and the reduced costs are not
    /// touched here. The dual method computes all three at its start. The primal method
    /// computes the basic values, and the duals only when its start is primal feasible; its
    /// phase-1 duals come at its first pass, after the limit test. So a primal run stopped at
    /// a limit of 0 on an infeasible start returns the multipliers the engine held.
    ///
    /// The dual steepest-edge weights stay when every exchange since they were last set to 1
    /// updated them. They are the dual loop's running values for the squared norms of the
    /// rows of B⁻¹, position by position in the engine's order: the norms themselves, as far
    /// as rounding and the loop's lower clip allow, when they were last set to 1 at the
    /// all-logical basis, where 1 is the norm of every row; set to 1 at another basis they
    /// need not be the norms. They read no bound, cost or nonbasic status, so the parent's
    /// serve the child. Weights that an exchange left behind (`dualWeightsStale`) begin again
    /// from 1, and the primal pricing weights always do (`resetPricingWeights`): both as
    /// after `loadBasis`.
    mutating func keepFactorization(takingStatusesOf parent: Basis) {
        for j in 0..<total where pos[j] < 0 {
            status[j] = nonbasicStatus(j, preferred: parent.status[j])
            placeNonbasic(j)
        }
        if dualWeightsStale {
            for k in 0..<m { dse[k] = 1 }
            dualWeightsStale = false
        }
        resetPricingWeights()
        rebuildHash()
    }

    /// `.basis`: validates the statuses (a nonbasic at a bound that no longer exists moves to
    /// the nearest finite bound; a basic variable outside its bounds simply is primal
    /// infeasible), and schedules one refactorization. If `basis.basic` is the engine's `head`,
    /// the factorization is kept: a `.basis` start on the basis the engine holds. A node start
    /// (`.incremental`) on a held basic set does not come here
    /// (`keepFactorization(takingStatusesOf:)`).
    mutating func loadBasis(_ basis: Basis) {
        guard basis.status.count == total else {
            warnings.append("the warm-start basis does not fit the problem; starting from the all-logical basis")
            installSlackBasis()
            return
        }
        if hasFactor && basis.basic == head {
            for j in 0..<total where pos[j] < 0 {
                let preferred = basis.status[j] == .basic ? status[j] : basis.status[j]
                status[j] = nonbasicStatus(j, preferred: preferred)
                placeNonbasic(j)
            }
            rebuildHash()
            return
        }

        var isBasic = [Bool](repeating: false, count: total)
        var newHead: [Int32] = []
        newHead.reserveCapacity(m)
        // The listed order first, then any other column marked basic.
        for column in basis.basic where newHead.count < m {
            let j = Int(column)
            guard j >= 0, j < total, basis.status[j] == .basic, !isBasic[j] else { continue }
            isBasic[j] = true
            newHead.append(column)
        }
        for j in 0..<total where newHead.count < m && basis.status[j] == .basic && !isBasic[j] {
            isBasic[j] = true
            newHead.append(Int32(j))
        }
        // Too few basic columns: logicals fill the rest. (Too many were cut off above.) A
        // singular result is repaired when it is factored.
        var i = 0
        while newHead.count < m && i < m {
            if !isBasic[n + i] {
                isBasic[n + i] = true
                newHead.append(Int32(n + i))
            }
            i += 1
        }
        head = newHead
        for j in 0..<total { pos[j] = -1 }
        for (k, column) in head.enumerated() {
            pos[Int(column)] = Int32(k)
            status[Int(column)] = .basic
        }
        for j in 0..<total where pos[j] < 0 {
            let preferred: BasisStatus = basis.status[j] == .basic ? .atLower : basis.status[j]
            status[j] = nonbasicStatus(j, preferred: preferred)
            placeNonbasic(j)
        }
        hasFactor = false
        for k in 0..<m { dse[k] = 1 }
        dualWeightsStale = false
        resetPricingWeights()
        rebuildHash()
    }

    /// `.primalPoint`: a triangular crash from a primal vector.
    ///
    /// Columns are ranked by distance from their nearest bound; up to m columns are accepted
    /// greedily when each adds a pivot of relative size ≥ 0.01 in a still-uncovered row;
    /// logicals fill the rest. Every accepted column is matched to a row of its own, so the
    /// basis is structurally nonsingular; when it is numerically singular all the same, the
    /// factorization's repair swaps the dependent columns for logicals. Primal phase 1 removes
    /// the residual infeasibility.
    mutating func crashFromPoint(_ point: [Double]) {
        guard point.count == n else {
            warnings.append("the warm-start point does not fit the problem; starting from the all-logical basis")
            installSlackBasis()
            return
        }
        var scaled = point
        if let scaling = lp.scaling { scaled = scaling.scalePrimal(point) }
        let feasibility = tol.primalFeasibility

        // Every column of [A −I] is a candidate, logicals included: where a row's activity at
        // the point is away from both row bounds, its logical is far from its bounds.
        let a = lp.a
        let activity = a.multiply(scaled)
        var ranked: [(column: Int32, distance: Double)] = []
        for j in 0..<n where lower[j] < upper[j] {
            let v = scaled[j]
            let distance = Swift.min(v - lower[j], upper[j] - v)
            if distance > feasibility * (1 + Swift.abs(v)) { ranked.append((Int32(j), distance)) }
        }
        for i in 0..<m where lower[n + i] < upper[n + i] {
            let s = activity[i]
            let distance = Swift.min(s - lower[n + i], upper[n + i] - s)
            if distance > feasibility * (1 + Swift.abs(s)) { ranked.append((Int32(n + i), distance)) }
        }
        ranked.sort { $0.distance != $1.distance ? $0.distance > $1.distance : $0.column < $1.column }

        // Row states: 0 = uncovered, 1 = held by an accepted structural column (`columnAtRow`),
        // 2 = held by its own logical.
        //
        // Columns are taken best-ranked first. A structural column takes its largest usable
        // entry (relative size ≥ 0.01) in an uncovered row; a logical takes its own row. When
        // the rows a column could use are all held, an augmenting path may move earlier
        // structural columns to other rows of theirs to make room. Accepting in rank order
        // along augmenting paths keeps the best-ranked set of columns that can be matched at
        // all (the matchable sets form a matroid); a first-come assignment does not.
        var rowState = [UInt8](repeating: 0, count: m)
        var columnAtRow = [Int32](repeating: -1, count: m)
        var visitedRow = [Int32](repeating: -1, count: m)
        var searchBudget = 64 * Swift.max(a.nnz, 1)   // bounds the total work of the searches
        var stackColumn: [Int32] = []
        var stackPointer: [Int] = []
        var pathRow: [Int32] = []
        var columnMaxCache = [Double](repeating: -1, count: n)
        var accepted = 0

        func columnMax(_ j: Int) -> Double {
            if columnMaxCache[j] < 0 { columnMaxCache[j] = a.maxAbs(inColumn: j) }
            return columnMaxCache[j]
        }

        /// Finds a row for structural column `start`, moving other structural columns along an
        /// augmenting path if needed. Depth-first with an explicit stack: task stacks are small.
        /// On success every column on the path holds the row it chose; the row `start` held
        /// before, if any, is the caller's to release.
        func findRow(for start: Int, stamp: Int32) -> Bool {
            stackColumn.removeAll(keepingCapacity: true)
            stackPointer.removeAll(keepingCapacity: true)
            pathRow.removeAll(keepingCapacity: true)
            stackColumn.append(Int32(start))
            stackPointer.append(a.colStart[start])
            while let top = stackColumn.last {
                let depth = stackColumn.count - 1
                let k = Int(top)
                let limit = 0.01 * columnMax(k)
                var p = stackPointer[depth]
                let end = a.colStart[k + 1]
                var descended = false
                while p < end {
                    let i = Int(a.rowIndex[p])
                    let magnitude = Swift.abs(a.values[p])
                    p += 1
                    searchBudget -= 1
                    if rowState[i] == 2 || magnitude < limit || magnitude == 0 || visitedRow[i] == stamp { continue }
                    visitedRow[i] = stamp
                    if rowState[i] == 0 {
                        pathRow.append(Int32(i))
                        for level in 0...depth { columnAtRow[Int(pathRow[level])] = stackColumn[level] }
                        rowState[i] = 1
                        return true
                    }
                    // The row is held by another structural column: try to move that one.
                    stackPointer[depth] = p
                    pathRow.append(Int32(i))
                    stackColumn.append(columnAtRow[i])
                    stackPointer.append(a.colStart[Int(columnAtRow[i])])
                    descended = true
                    break
                }
                if !descended {
                    stackColumn.removeLast()
                    stackPointer.removeLast()
                    if !pathRow.isEmpty { pathRow.removeLast() }
                }
                if searchBudget <= 0 { return false }
            }
            return false
        }

        for (order, candidate) in ranked.enumerated() {
            if accepted == m { break }
            let stamp = Int32(order)
            let column = Int(candidate.column)
            if column >= n {
                // A logical can only cover its own row.
                let i = column - n
                if rowState[i] == 0 {
                    rowState[i] = 2
                    accepted += 1
                } else if rowState[i] == 1, searchBudget > 0 {
                    let holder = Int(columnAtRow[i])
                    visitedRow[i] = stamp
                    if findRow(for: holder, stamp: stamp) {
                        columnAtRow[i] = -1
                        rowState[i] = 2
                        accepted += 1
                    }
                }
                continue
            }
            let threshold = 0.01 * columnMax(column)
            guard threshold > 0 else { continue }
            // The direct case: the largest usable entry in a row nobody holds.
            var bestRow = -1
            var best = 0.0
            for p in a.colStart[column]..<a.colStart[column + 1] {
                let i = Int(a.rowIndex[p])
                let magnitude = Swift.abs(a.values[p])
                if rowState[i] == 0 && magnitude >= threshold && magnitude > best {
                    best = magnitude
                    bestRow = i
                }
            }
            if bestRow >= 0 {
                rowState[bestRow] = 1
                columnAtRow[bestRow] = Int32(column)
                accepted += 1
            } else if searchBudget > 0, findRow(for: column, stamp: stamp) {
                accepted += 1
            }
        }

        // Values: nonbasic structurals on the bound nearest to the point; nonbasic logicals
        // on the bound nearest to the row's activity at the point.
        for j in 0..<total { pos[j] = -1 }
        for i in 0..<m {
            let column = columnAtRow[i] >= 0 ? Int(columnAtRow[i]) : n + i
            head[i] = Int32(column)
            pos[column] = Int32(i)
            status[column] = .basic
        }
        for j in 0..<n where pos[j] < 0 {
            x[j] = scaled[j]
            status[j] = nonbasicStatus(j, preferred: .free)
            placeNonbasic(j)
        }
        for i in 0..<m where pos[n + i] < 0 {
            x[n + i] = activity[i]
            status[n + i] = nonbasicStatus(n + i, preferred: .free)
            placeNonbasic(n + i)
        }
        hasFactor = false
        for k in 0..<m { dse[k] = 1 }
        dualWeightsStale = false
        resetPricingWeights()
        rebuildHash()
    }

    /// `.crash(.triangular)`: structural columns are chosen to form a triangular basis by the
    /// classic LTSF ordering — singleton columns first — giving far fewer phase-1 iterations
    /// than the all-logical basis on structured models.
    ///
    /// A column's count is the number of its entries in rows that are still free to be pivot
    /// rows. The column with the smallest count goes first; its largest entry in a free row
    /// becomes the pivot, that row is covered, and the column's other free rows are handed to
    /// their logicals. Ties prefer free columns, then one-sided, then boxed ones.
    mutating func triangularCrash() {
        let a = lp.a
        let aT = lp.aT
        var rowState = [UInt8](repeating: 0, count: m)
        for i in 0..<m where lower[n + i] == -.infinity && upper[n + i] == .infinity { rowState[i] = 2 }
        var count = [Int](repeating: 0, count: n)
        var maxCount = 0
        for j in 0..<n where lower[j] < upper[j] {
            var c = 0
            for p in a.colStart[j]..<a.colStart[j + 1] where rowState[Int(a.rowIndex[p])] == 0 { c += 1 }
            count[j] = c
            if c > maxCount { maxCount = c }
        }
        /// Lower is better: free columns first, then one-sided, then boxed.
        func preference(_ j: Int) -> Int {
            let hasLower = lower[j] > -.infinity
            let hasUpper = upper[j] < .infinity
            return (hasLower ? 1 : 0) + (hasUpper ? 1 : 0)
        }
        // Bucket queue by count, with lazy deletion.
        var buckets = [[Int32]](repeating: [], count: maxCount + 1)
        for preferenceClass in 0...2 {
            for j in 0..<n where lower[j] < upper[j] && count[j] > 0 && preference(j) == preferenceClass {
                buckets[count[j]].append(Int32(j))
            }
        }
        var cursor = [Int](repeating: 0, count: maxCount + 1)
        var used = [Bool](repeating: false, count: n)
        var columnAtRow = [Int32](repeating: -1, count: m)
        var level = 1
        while level <= maxCount {
            guard cursor[level] < buckets[level].count else {
                level += 1
                continue
            }
            let j = Int(buckets[level][cursor[level]])
            cursor[level] += 1
            if used[j] || count[j] != level { continue }   // stale entry
            used[j] = true
            var columnMax = 0.0
            var bestRow = -1
            var best = 0.0
            for p in a.colStart[j]..<a.colStart[j + 1] {
                let magnitude = Swift.abs(a.values[p])
                if magnitude > columnMax { columnMax = magnitude }
                let i = Int(a.rowIndex[p])
                if rowState[i] == 0 && magnitude > best {
                    best = magnitude
                    bestRow = i
                }
            }
            guard bestRow >= 0, best >= 0.01 * columnMax else { continue }
            // Cover the pivot row and retire the column's other free rows.
            var changedRows: [Int] = []
            for p in a.colStart[j]..<a.colStart[j + 1] {
                let i = Int(a.rowIndex[p])
                if rowState[i] == 0 {
                    rowState[i] = i == bestRow ? 1 : 2
                    changedRows.append(i)
                }
            }
            columnAtRow[bestRow] = Int32(j)
            // Every other column with an entry in a retired row loses one candidate row.
            var lowest = level
            for i in changedRows {
                for p in aT.colStart[i]..<aT.colStart[i + 1] {
                    let k = Int(aT.rowIndex[p])
                    if used[k] || count[k] == 0 { continue }
                    count[k] -= 1
                    if count[k] > 0 {
                        buckets[count[k]].append(Int32(k))
                        if count[k] < lowest { lowest = count[k] }
                    }
                }
            }
            level = lowest
        }

        for j in 0..<total { pos[j] = -1 }
        for i in 0..<m {
            let column = columnAtRow[i] >= 0 ? Int(columnAtRow[i]) : n + i
            head[i] = Int32(column)
            pos[column] = Int32(i)
            status[column] = .basic
        }
        for j in 0..<total where pos[j] < 0 {
            status[j] = Basis.nonbasicStatus(lower: lower[j], upper: upper[j])
            placeNonbasic(j)
        }
        hasFactor = false
        for k in 0..<m { dse[k] = 1 }
        dualWeightsStale = false
        resetPricingWeights()
        rebuildHash()
    }

    /// Installs the starting basis a warm start asks for.
    mutating func prepare(_ warmStart: WarmStart) {
        restoreTrueData()
        switch warmStart {
        case .none, .crash(.slack):
            resetBoundsToProblem()
            installSlackBasis()
        case .crash(.triangular):
            resetBoundsToProblem()
            triangularCrash()
        case .basis(let basis):
            loadBasis(basis)
        case .incremental(let parent, let changes):
            // The changes are the node's bounds relative to the engine's problem. A node's
            // start is one bound change from optimal: `.automatic` does not perturb it
            // (specification v0.2 §4.6), and the run follows `.onStall`.
            dualStartPending = false
            resetBoundsToProblem()
            if holdsBasicSet(of: parent) {
                hotStarts += 1
                keepFactorization(takingStatusesOf: parent)
            } else {
                coldStarts += 1
                loadBasis(parent)
            }
            applyBoundChanges(changes)
        case .primalPoint(let point):
            resetBoundsToProblem()
            crashFromPoint(point)
        }
    }

    // MARK: - Driver

    /// One engine run: prepares the start, runs the method, removes perturbations and maps
    /// every way of stopping to an outcome. Only `SolverError` is thrown.
    ///
    /// `face` and `faceDuals` are for crossover (§8.4): bound changes that hold a set of
    /// columns on the bounds an interior-point solution says they rest on, and that solution's
    /// row duals. The method first runs with the face in place, which ends on a vertex of it;
    /// the duals are then pushed onto that vertex's basis (`pushDuals`); the run on the
    /// engine's real bounds that follows decides the answer whatever the first two did.
    package mutating func run(
        method: Simplex.Method, warmStart: WarmStart, cutoff: Double?, iterationLimit: Int?,
        gate: inout WorkGate, face: [BoundChange] = [], faceDuals: [Double]? = nil
    ) async throws -> SimplexOutcome {
        iterations = 0
        phase1Iterations = 0
        startPerturbations = 0
        // A run with a cutoff is not perturbed at its start (`.automatic`, specification v0.2
        // §4.6): under perturbed costs the dual loop does not test the cutoff.
        dualStartPending = cutoff == nil
        refactorizations = 0
        artificialBoundInstalls = 0
        consecutiveResidualFailures = 0
        blandRemaining = 0
        fragilePivots = 0
        warnings.removeAll()
        lastPrimalRay = nil
        lastDualRay = nil
        claimAsStored = nil
        if faults.plantedDefense { defenseLog.record(.finalCheckFailed, "planted by the fault hook") }
        clearTaboo()
        lastMethod = method
        let cap = Swift.min(iterationLimit ?? Int.max, config.iterationCap(rows: m, columns: n))
        let runStarted = Deadline.now
        defer { lastRunSeconds = secondsSince(runStarted) }
        prepare(warmStart)
        // A lower bound above its upper bound. Neither method measures a nonbasic column
        // against both of its bounds, so a run on such bounds would end "optimal" on a point
        // outside them. There is no ray: no combination of rows proves a crossed bound.
        if let crossed = crossedTrueBound() {
            warnings.append("the problem is infeasible: \(crossed)")
            return conclude(.infeasible)
        }

        // True while the bounds of a face are in place. A stop or a failure inside the pass on
        // the face leaves `drive` by a throw: the face comes off before the run concludes, as
        // it does when the pass returns, so that what the outcome claims (its bound,
        // specification v0.2 §4.4) is claimed of the problem and not of the face. A bound
        // proven on the face is a bound of the face only (review of STB-03.3, finding 1).
        var faceInPlace = false
        do {
            if !face.isEmpty {
                applyFace(face)
                faceInPlace = true
                // Whatever this pass concludes — a vertex of the face, or that the face was
                // misidentified — the pass on the real bounds below decides the answer.
                let onFace = try await drive(method: method, cutoff: nil, cap: cap, gate: &gate)
                resetBoundsToProblem()
                faceInPlace = false
                if onFace == .optimal, let faceDuals {
                    // The push exchanges basic columns without the dual weights.
                    dualWeightsStale = true
                    try await pushDuals(faceDuals, iterationLimit: cap, gate: &gate)
                }
            }
            var status = try await drive(method: method, cutoff: cutoff, cap: cap, gate: &gate)
            // Two of the statuses are claims, and each has a proof that is checked before the
            // claim leaves the run, whichever pass made it. Each claim gets one more pass, and an
            // "infeasible" without a proof beyond what the rows are known to gets one of its own.
            var deciding = method
            var repeated = false
            var consulted = false
            var moved = false
            while true {
                if status == .unbounded, faults.unboundedReadAsInfeasible > 0 {
                    faults.unboundedReadAsInfeasible -= 1
                    status = .infeasible
                    lastDualRay = nil
                }
                if status == .unbounded,
                    !unboundedIsVerified(
                        makeOutcome(.unbounded, dualFeasible: false, primalFeasible: true),
                        inWholeNumbers: cutoff == nil && iterationLimit == nil) {
                    // "Unbounded" is a claim and the primal ray is its proof, on the problem as
                    // given (specification v0.2 §4.1). A ray that fails the check is not
                    // returned: the method that made the claim runs once more from the basis
                    // it ended on, and a second ray that fails ends the run.
                    guard !repeated else { throw EngineFailure.numerical(Simplex.unverifiedRay) }
                    repeated = true
                    status = try await repeatUnbounded(method: deciding, cutoff: cutoff, cap: cap, gate: &gate)
                } else if status == .infeasible {
                    // "Infeasible" is a claim and the dual ray is its proof. Both methods
                    // conclude it when they can make no further progress, which on an
                    // ill-conditioned basis is not the same thing: without a ray that proves
                    // it, nothing is established. The other method decides, from the
                    // all-logical basis; an "infeasible" from it needs its own proof.
                    let proven = certifyInfeasibility()
                    if !proven, !consulted {
                        consulted = true
                        status = try await secondOpinion(after: method, cutoff: cutoff, cap: cap, gate: &gate)
                        deciding = method == .primal ? .dual : .primal
                        continue
                    }
                    if !moved, let sides = sidesThatUndoTheClaim() {
                        // The certificate holds on the numbers as they are stored by less than
                        // the last places the rows are known to, or not even there: every point
                        // the model was made for misses a row of large numbers by as much. That
                        // is no violation, and the proof may not call it one. The method decides
                        // on the sides moved out by it.
                        moved = true
                        claimAsStored = proven ? lastDualRay : nil
                        status = try await decideOnMovedSides(
                            sides, method: deciding, cutoff: cutoff, cap: cap, gate: &gate)
                        // A claim that neither method could prove may have overlooked a point,
                        // and that is what the pass is for: another "infeasible" from it does not
                        // make up for the proof that was missing.
                        if proven || status != .infeasible { continue }
                    } else if proven {
                        break
                    }
                    await warn(Simplex.uncertifiedInfeasibility)
                    throw EngineFailure.numerical(Simplex.uncertifiedInfeasibility)
                } else {
                    break
                }
            }
            claimAsStored = nil
            // A whole solve (no cutoff, no iteration budget of a caller that solves many related
            // problems) ends with a second look at tighter tolerances.
            if status == .optimal, cutoff == nil, iterationLimit == nil, !faults.skipRefinement {
                try await refine(gate: &gate)
            }
            return conclude(status)
        } catch let signal as StopSignal {
            if faceInPlace { leaveFace() }
            return conclude(.stopped(signal))
        } catch let failure as EngineFailure {
            guard case .numerical(let message) = failure else {
                throw SolverError.internalInconsistency("unexpected engine failure")
            }
            if faceInPlace { leaveFace() }
            if let ray = claimAsStored {
                await warn(Simplex.movedSidesFailedWarning(message))
                lastDualRay = ray
                return conclude(.infeasible)
            }
            return conclude(.numericalFailure(message))
        } catch let error as SolverError {
            throw error
        } catch {
            throw SolverError.internalInconsistency("\(error)")
        }
    }

    /// The iterations of a clean-up past which the run says that it was long (specification
    /// v0.2 §4.6): `longCleanUpIterations`, or a tenth of the rows where that is more.
    static func longCleanUp(rows: Int) -> Int { Swift.max(longCleanUpIterations, rows / 10) }

    /// The cap a clean-up had before specification v0.2 §4.6 took it off. It protects nothing
    /// now but the reader of a run's warnings: a clean-up past it is reported, not stopped.
    static var longCleanUpIterations: Int { SimplexConstants.longCleanUpIterations }

    /// Warns when a clean-up took more than `longCleanUp(rows:)` iterations: once for that
    /// clean-up, when it has returned, with the count.
    mutating func warnIfLong(cleanUpAfter kind: String, iterations taken: Int) async {
        let threshold = Self.longCleanUp(rows: m)
        guard taken > threshold else { return }
        await warn(
            "the clean-up after \(kind) perturbation took \(taken) iterations, more than the \(threshold) past which it is reported")
    }

    /// Runs the requested method, with dual phase 1 when the start is not dual feasible, then
    /// removes any perturbation and lets the other method clean up; an "unbounded" concluded
    /// while the bounds were perturbed or shifted is decided again on the true bounds when its
    /// point is outside them. A clean-up has no cap of its own (specification v0.2 §4.6): it
    /// runs to `cap`, the run's iteration limit, and under the gate, and ending there it ends
    /// the run at its iteration limit; only a test's `faults.cleanupIterationLimit` makes
    /// passing a budget a failure.
    mutating func drive(
        method: Simplex.Method, cutoff: Double?, cap: Int, gate: inout WorkGate
    ) async throws -> SimplexOutcome.Status {
        var status: SimplexOutcome.Status
        switch method {
        case .primal:
            status = try await runPrimal(iterationLimit: cap, gate: &gate)
        case .dual:
            status = try await runDualFromAnyStart(cutoff: cutoff, cap: cap, gate: &gate)
        }

        // An "unbounded" concluded while the bounds were perturbed or shifted is a claim about
        // that relaxation. Its ray is a ray of the true problem too (neither moves a bound that
        // is infinite or makes one so), but it proves the true problem unbounded only beside a
        // point of the true problem (`verification/lean/BoundShiftUnbounded.lean`:
        // `shift_keeps_rays`, `shifted_ray_proves_unbounded_iff_feasible`,
        // `an_unbounded_relaxation_proves_nothing`; review of STB-07, finding 1). The
        // perturbation comes off; when the point is then outside the true bounds the primal
        // method decides again on them, a clean-up pass in which no shift and no perturbation
        // starts: an "unbounded" from it rests on a point of the true problem
        // (`shifted_ray_with_a_true_point`), an "infeasible" goes to the run's certificate check.
        if status == .unbounded, boundsPerturbed {
            removeBoundPerturbation()
            if primalInfeasibility().max > 0 {
                lastPrimalRay = nil
                let first = iterations
                let limit = faults.cleanupIterationLimit.map { first + $0 } ?? cap
                status = try await runPrimalCleanup(iterationLimit: limit, gate: &gate)
                if status == .iterationLimit, let budget = faults.cleanupIterationLimit {
                    throw EngineFailure.numerical("the clean-up after bound perturbation exceeded \(budget) iterations")
                }
                await warnIfLong(cleanUpAfter: "bound", iterations: iterations - first)
            }
        }
        guard status == .optimal else { return status }

        // Bounds were perturbed by the primal method: the basis is dual feasible for the true
        // costs, so the dual method repairs whatever the true bounds make infeasible.
        if boundsPerturbed {
            removeBoundPerturbation()
            // A clean-up is not the dual method's start (`.automatic`, specification v0.2 §4.6).
            dualStartPending = false
            if primalInfeasibility().max > 0 {
                let first = iterations
                let limit = faults.cleanupIterationLimit.map { first + $0 } ?? cap
                let cleaned = try await runDual(iterationLimit: limit, cutoff: nil, gate: &gate)
                if cleaned == .iterationLimit, let budget = faults.cleanupIterationLimit {
                    throw EngineFailure.numerical("the clean-up after bound perturbation exceeded \(budget) iterations")
                }
                await warnIfLong(cleanUpAfter: "bound", iterations: iterations - first)
                status = cleaned
            }
        }
        // Costs were perturbed (or shifted) by the dual method: the basis is primal feasible,
        // so the primal method repairs whatever the true costs make dual infeasible.
        if costsPerturbed, status == .optimal {
            await removeCostPerturbation()
            if dualInfeasibility() > tol.dualFeasibility {
                let first = iterations
                let limit = faults.cleanupIterationLimit.map { first + $0 } ?? cap
                let cleaned = try await runPrimalCleanup(iterationLimit: limit, gate: &gate)
                if cleaned == .iterationLimit, let budget = faults.cleanupIterationLimit {
                    throw EngineFailure.numerical("the clean-up after cost perturbation exceeded \(budget) iterations")
                }
                await warnIfLong(cleanUpAfter: "cost", iterations: iterations - first)
                status = cleaned
            }
        }
        return status
    }

    // MARK: - Refinement

    /// The feasibility tolerance the refinement pass aims for, on the scaled problem: three
    /// decades under the default tolerance.
    static var refinedTolerance: Double { SimplexConstants.refinedTolerance }

    /// How far above unit roundoff, relative to the size of the terms it is computed from, a
    /// violation must lie to count as a property of the vertex and not of its arithmetic.
    static var refinementNoiseFactor: Double { SimplexConstants.refinementNoiseFactor }

    /// The largest sum of magnitudes a basic value (per row: Σ|a_ij·x_j| and the logical) and
    /// a reduced cost (per nonbasic column: |c_j| + Σ|a_ij·y_i|) are computed from. Rounding
    /// leaves errors proportional to these in a recomputed vertex.
    func refinementScales() -> (primal: Double, dual: Double) {
        var rowTerms = [Double](repeating: 0, count: m)
        var dualScale = 0.0
        let a = lp.a
        for j in 0..<n {
            let xj = Swift.abs(x[j])
            var terms = Swift.abs(cost[j])
            for p in a.colStart[j]..<a.colStart[j + 1] {
                let i = Int(a.rowIndex[p])
                let magnitude = Swift.abs(a.values[p])
                rowTerms[i] += magnitude * xj
                terms += magnitude * Swift.abs(y[i])
            }
            if pos[j] < 0, terms > dualScale { dualScale = terms }
        }
        var primalScale = 0.0
        for i in 0..<m {
            let terms = rowTerms[i] + Swift.abs(x[n + i])
            if terms > primalScale { primalScale = terms }
            if pos[n + i] < 0 {
                let logical = Swift.abs(cost[n + i]) + Swift.abs(y[i])
                if logical > dualScale { dualScale = logical }
            }
        }
        return (primalScale, dualScale)
    }

    /// One step of iterative refinement on the basic values (specification v0.2 §4.3).
    ///
    /// The residual is r = B·x_B + N·x_N in the logical form `[A −I]`: for row i, a_ij·x_j
    /// summed over every structural column, basic or not, less the value of the row's
    /// logical. Each row is summed in a `CompensatedSum`, which keeps what each product and
    /// each addition rounds away in a second sum; that sum is itself a plain one, so what its
    /// own additions round away is lost, and a product under 2⁻⁹⁶⁹ can lose part of its error
    /// (`DoubleDouble.swift`): the result is not exact in general. At a vertex the terms
    /// cancel, and a plain sum returns the residual with an error of its size or larger, 0
    /// included: on the row of `aRowWhosePlainSumMissesByMoreThanItsFloorIsUnderItAfterOneCall`
    /// a plain sum gives 0 where the residual is more than ten rounding floors. Then B·δ = −r
    /// is solved with the factorization at hand, and x_B ← x_B + δ.
    ///
    /// In exact arithmetic, where B is injective and δ solves B·δ = −r exactly, the corrected
    /// point is the basic solution for the nonbasic values x_N as they stand (at a bound or
    /// not), wherever x_B started; and the step is that of §4.3, which writes it with the
    /// other sign (`verification/lean/ResidualCorrection.lean`: `correction_is_exact`,
    /// `corrected_point_is_the_basic_solution`, `spec_form_at_zero`). What the Lean file takes
    /// as given: that δ exists and solves the system exactly (a hypothesis; no theorem proves
    /// that it exists, and the factorization computes it in doubles); that position k of the
    /// solve is the value of column `head[k]` (the contract of `ftran`, not modelled); and the
    /// logical's −x term, which is added outside `residual_sums_every_column` (that theorem
    /// sums the structural columns only).
    ///
    /// Returns ‖r‖∞ as it was before the correction. Only basic values move: the nonbasic
    /// values, the basis and the duals stay as they are.
    ///
    /// Two cases are left as they are, with the residual still returned. Without a
    /// factorization of the current basis (`hasFactor`) there is nothing to solve with: the
    /// factors of another basis B′ leave (B − B′)·δ behind, which can be more than was there.
    /// And a residual that is not finite is returned as infinity: an iterate that is not
    /// finite, a product or a row sum that overflows, or a row whose compensated sum has no
    /// number where its plain sum is finite (`DoubleDouble.swift`). A correction made from it
    /// would put a value that is not a number, or an infinity, into the basic values the solve
    /// carries it to, which need not be every one.
    mutating func residualCorrection() -> Double {
        var rows = [CompensatedSum](repeating: CompensatedSum(), count: m)
        let a = lp.a
        for j in 0..<n {
            let xj = x[j]
            if xj == 0 { continue }
            for p in a.colStart[j]..<a.colStart[j + 1] {
                rows[Int(a.rowIndex[p])].addProduct(a.values[p], xj)
            }
        }
        var norm = 0.0
        for i in 0..<m {
            rows[i].add(-x[n + i])
            let residual = rows[i].value
            guard residual.isFinite else { return .infinity }
            work[i] = -residual
            norm = Swift.max(norm, Swift.abs(residual))
        }
        guard hasFactor else { return norm }
        factor.ftran(&work)
        for k in 0..<m { x[Int(head[k])] += work[k] }
        return norm
    }

    /// The most calls of `residualCorrection` on one answer: the passes of specification v0.2
    /// §4.3 (§4.9).
    static var residualRefinementPasses: Int { SimplexConstants.residualRefinementPasses }

    /// The factor by which the residual must fall from one call of `residualCorrection` to the
    /// next for the loop to call it again: the "factor of 4" of specification v0.2 §4.3 (§4.9).
    /// It protects the loop from spending its calls on a residual that no longer falls, where
    /// what is left is rounding and a further correction moves the values by noise.
    static var residualRefinementFall: Double { SimplexConstants.residualRefinementFall }

    /// Refines the basic values of the answer `refine` is about to leave (specification v0.2
    /// §4.3): `residualCorrection` is called while the residual it returns falls by a factor
    /// of at least 4 from one call to the next, and at most `residualRefinementPasses` times.
    ///
    /// A call returns ‖r‖∞ as it was before its own correction, so what a correction left is
    /// known only from the next call. A call whose residual is not finite corrects nothing
    /// and ends the loop. Otherwise the first call corrects and a second call follows, and a
    /// third follows when the second returned at most a quarter of what the first returned.
    /// Each call that returns a finite residual corrects, the last one too: what its
    /// correction left is not measured, also when the correction before it left more than it
    /// found (`verification/lean/ResidualRefinementLoop.lean`).
    ///
    /// Without a factorization of the current basis (`hasFactor`) no call would correct
    /// anything, and none is made; nor under `faults.skipResidualRefinement`, the hook through
    /// which a test sees the loop at each place it is called. A factorization that carries
    /// updates is replaced by a fresh one of the same basis before the first call; if the basis
    /// cannot be factored afresh, nothing is corrected and the factorization is dropped.
    ///
    /// The loop moves values `refine` has already judged, so the values it started from are
    /// kept, and put back after it unless the corrected point is acceptable: every basic value
    /// finite, and the largest excess of a basic value over its working bounds at most the
    /// larger of `tol.primalFeasibility` and the largest excess of the values it started from
    /// (`basicExcess`; closing review of group STB-04, finding 1). So an answer within the
    /// tolerance stays within it, a correction that is acceptable is kept, and one that is not
    /// leaves the values as they were, bit for bit (`verification/lean/
    /// ResidualRefinementGuard.lean`: `guarded_is_loop_or_start`,
    /// `guarded_keeps_an_acceptable_correction`, `guarded_puts_back_the_start`,
    /// `guarded_excess_bound`, `guarded_stays_within_tolerance`, `guarded_finite`; they hold
    /// for any loop). Finiteness is tested on its own: an excess computed from a value that is
    /// not a number compares as nothing (`finiteness_must_be_tested`).
    mutating func refineResidual() {
        guard !faults.skipResidualRefinement, hasFactor else { return }
        if factor.updatesSinceRefactor > 0 {
            // Factors that carry updates are those of another matrix: the update file drops
            // small entries, and a solve with them leaves (B − B′)·δ behind
            // (`inexact_solve_leaves_the_difference_of_the_matrices` in `verification/lean/
            // ResidualCorrection.lean`; review of STB-04.7, finding 4). The basis is factored
            // afresh first, as it is; where that fails the answer stands as it is, uncorrected.
            do throws(NumericalError) {
                try factor.refactor(basic: head, lp: lp)
            } catch {
                hasFactor = false
                return
            }
            refactorizations += 1
            residualCheckDue = false
        }
        var started = [Double](repeating: 0, count: m)
        for k in 0..<m { started[k] = x[Int(head[k])] }
        let before = basicExcess()
        var previous = Double.infinity
        for _ in 0..<Self.residualRefinementPasses {
            let residual = residualCorrection()
            // A residual that is not finite was not corrected. A quarter of infinity is
            // infinity: the first residual is compared with nothing.
            guard residual.isFinite, residual <= previous / Self.residualRefinementFall else { break }
            previous = residual
        }
        let after = basicExcess()
        guard after.finite, after.largest <= Swift.max(tol.primalFeasibility, before.largest) else {
            for k in 0..<m { x[Int(head[k])] = started[k] }
            return
        }
    }

    /// Whether every basic value is finite, and the largest excess of a finite basic value over
    /// its working bounds, `max(lower − v, v − upper, 0)`: what the put-back of
    /// `refineResidual` compares. Unlike `primalInfeasibility`, nothing under the tolerance is
    /// left out, and a value that is not finite is reported as such rather than compared.
    func basicExcess() -> (finite: Bool, largest: Double) {
        var finite = true
        var largest = 0.0
        for k in 0..<m {
            let j = Int(head[k])
            let value = x[j]
            guard value.isFinite else {
                finite = false
                continue
            }
            largest = Swift.max(largest, lower[j] - value, value - upper[j])
        }
        return (finite, largest)
    }

    /// A second look at an optimal basis, at tolerances near what double precision supports.
    ///
    /// "Optimal" means that no bound and no reduced-cost sign is violated by more than the
    /// tolerances. On an ill-conditioned problem that is true of several neighbouring bases
    /// whose vertices lie far apart: the residual that tells them apart is smaller than the
    /// tolerance. (The 8 × 8 Hilbert matrix as an equality system is the textbook case: with
    /// seven of its eight columns basic every row holds to 2e-10, at a point whose distance
    /// from the only solution is 1.) So when the recomputed vertex still shows a violation
    /// that stands clear of rounding — above `refinedTolerance`, and above
    /// `refinementNoiseFactor` units of roundoff on the terms it was computed from — the
    /// method goes on with the tolerances lowered to that level, and with pivots down to the
    /// same relative size allowed, for a bounded number of pivots.
    ///
    /// The pivots of the pass can only replace an optimal answer by a better one. If it ends
    /// in anything but an optimal basis — a limit, a stop signal, a numerical failure, or a
    /// verdict of infeasible or unbounded, which at these tolerances is not to be trusted —
    /// the engine returns to the basis it started from, and that answer stands. (The residual
    /// refinement that comes last, below, is held to less: what it leaves is kept only where
    /// every basic value is finite and no further outside its bounds than the tolerance or than
    /// before; otherwise the values it started from are put back.)
    ///
    /// The basis it started from is the one the method ended on. If the fresh factorization
    /// at the start of the pass refuses that basis and `refactorize` replaces columns, the
    /// pass does not look at the replacement: the method's answer on updated factors stands
    /// if `answerCheck` finds it an optimal point, with a warning, and the run is a numerical
    /// failure if not. The same is done when the basis is accepted but its vertex, recomputed
    /// on the fresh factorization, is not optimal at the run's own tolerances and the pass
    /// leaves without an optimal basis (or cannot start, rounding being at the level of the
    /// tolerances).
    ///
    /// Last, where the answer that stands is the vertex of a basis that the engine holds a
    /// factorization of — the basis the pass started from, when it is optimal at the tighter
    /// tolerances, when rounding leaves nothing to refine, or when the pass gave up; the basis
    /// it pivoted to, when the pass was accepted — the basic values are refined by
    /// `refineResidual`, before the outcome is made and `Simplex` measures the answer. That
    /// factorization is fresh, except after an accepted pass, where it can carry updates and
    /// `refineResidual` factors the basis afresh before it solves. The values the refinement
    /// moves are compared with their working bounds again, and put back where the corrected
    /// point is not acceptable (`refineResidual`). The warnings of the pass name the answer
    /// after the refinement. An answer that stands on the method's own iterates
    /// (`standOnUpdatedAnswer`) is left as it is, and so is one put back after a stop signal,
    /// for which nothing is factored. A run whose two feasibility tolerances are both at
    /// `refinedTolerance` or under, or whose problem has no row, leaves at the first line, and
    /// nothing is refined.
    mutating func refine(gate: inout WorkGate) async throws {
        let target = Self.refinedTolerance
        guard tol.primalFeasibility > target || tol.dualFeasibility > target, m > 0 else { return }
        // The verdict was reached on a fresh factorization; if not, make it one, so that what
        // is measured below is the vertex and not the drift of the updates.
        // The method's answer, when the vertex measured below is a recomputation of it.
        var updated: Answer? = nil
        if !hasFactor || factor.updatesSinceRefactor > 0 {
            // The answer as the method left it, on updated factors.
            let reached: Answer = (status: status, head: head, pos: pos, x: x, y: y, d: d)
            try refactorize()
            if head != reached.head {
                // The factorization refused the basis and `refactorize` put other columns in
                // its place. That is not the basis the method proved optimal, and its vertex
                // answers nothing: the pass has no vertex to look at.
                reinstate(reached)
                hasFactor = false
                try await standOnUpdatedAnswer(
                    because: "the optimal basis could not be factored afresh (a fresh factorization judges it singular)")
                return
            }
            computePrimals()
            await computeDualsAsync()
            updated = reached
        }
        let scales = refinementScales()
        let roundoff = Self.refinementNoiseFactor * Double.ulpOfOne
        let strict = Tolerances.refined(
            from: tol, primal: Swift.max(target, roundoff * scales.primal),
            dual: Swift.max(target, roundoff * scales.dual), pivot: target)
        guard strict.primalFeasibility < tol.primalFeasibility || strict.dualFeasibility < tol.dualFeasibility else {
            // Rounding is at the level of the tolerances: there is nothing to refine. A vertex
            // recomputed above has not been measured yet, though, and "optimal" was said of
            // the iterates the method ended on.
            if let updated, primalInfeasibility().max > 0 || dualInfeasibility() > tol.dualFeasibility {
                reinstate(updated)
                try await standOnUpdatedAnswer(because: Self.vertexNotOptimal)
            } else {
                refineResidual()
            }
            await warnIfIllConditioned()
            return
        }
        let entry = tol
        tol = strict
        let primalViolation = primalInfeasibility().max
        let dualViolation = dualInfeasibility()
        guard primalViolation > 0 || dualViolation > strict.dualFeasibility else {
            // Optimal at the tighter tolerances as well: the usual case.
            tol = entry
            refineResidual()
            await warnIfIllConditioned()
            return
        }

        // The answer the run already has, kept whole: the iterates as well as the basis, so
        // that going back to it costs a copy and not a factorization.
        let start = (status: status, head: head, pos: pos, x: x, y: y, d: d)
        let startMethod = lastMethod
        let savedSuppression = suppressPerturbation
        suppressPerturbation = true
        var accepted = false
        var stopped = false
        do {
            if faults.stopInsideRefinement { throw StopSignal.cancelled }
            let budget = iterations + (faults.refinementIterationLimit ?? Swift.min(500, Swift.max(50, 2 * m)))
            // Dual feasible: the dual method repairs the bounds. Otherwise the primal method,
            // whose composite phase 1 takes any start.
            let method: Simplex.Method = dualViolation <= strict.dualFeasibility ? .dual : .primal
            let before = iterations
            let status = try await drive(method: method, cutoff: nil, cap: budget, gate: &gate)
            refineEnds.append(RefineEnd(status: "\(status)", ray: lastPrimalRay, iterations: iterations - before, dual: dualViolation, target: strict.dualFeasibility))
            accepted = status == .optimal
        } catch is StopSignal {
            // Cancellation or the deadline inside the pass does not undo the answer the run
            // already has, and must not make the caller wait for it either.
            stopped = true
        } catch {
            // Nor does a numerical failure.
            accepted = false
        }
        tol = entry
        suppressPerturbation = savedSuppression
        lastMethod = startMethod
        lastPrimalRay = nil
        lastDualRay = nil

        if !accepted {
            // Back to the vertex the run had proved optimal. The factorization belongs to
            // whatever basis the pass reached, so it is dropped; after a stop signal nothing
            // is rebuilt — the outcome needs the iterates, which are restored, and the caller
            // is waiting.
            restoreTrueData()
            status = start.status
            head = start.head
            pos = start.pos
            x = start.x
            y = start.y
            d = start.d
            hasFactor = false
            for k in 0..<m { dse[k] = 1 }
            dualWeightsStale = false
            resetPricingWeights()
            rebuildHash()
            // The vertex just restored is a recomputation of the method's answer. If it is
            // not optimal at the run's own tolerances, "optimal" is not true of it; the
            // iterates the method ended on are the answer, if anything is.
            if let updated, primalViolation > entry.primalFeasibility || dualViolation > entry.dualFeasibility {
                reinstate(updated)
                try await standOnUpdatedAnswer(because: Self.vertexNotOptimal)
                return
            }
            if stopped { return }
            try refactorize()
        }
        // The vertex the pass was accepted on, or the one the run returned to.
        refineResidual()
        // The numbers the warnings name are the answer's, as it is returned: they are read
        // after the loop (closing review of group STB-04, finding 3).
        if accepted {
            var moved = 0.0
            for j in 0..<n { moved = Swift.max(moved, Swift.abs(x[j] - start.x[j]) / (1 + Swift.abs(start.x[j]))) }
            if moved > 1e-6 {
                await warn(
                    "the first optimal basis was optimal only within the tolerances; pivoting on at tolerance "
                        + "\(Swift.min(strict.primalFeasibility, strict.dualFeasibility)) moved the solution by up to \(moved) "
                        + "(relative, scaled problem): the problem is ill-conditioned or has alternative optima")
            }
        } else {
            // The primal part is the largest excess of a basic value of the answer over its
            // bounds, nothing under the tolerance left out; the dual part is the start's, which
            // the loop does not move.
            let left = basicExcess()
            let remaining = Swift.max(left.finite ? left.largest : .infinity, dualViolation)
            if remaining > 10 * Swift.max(strict.primalFeasibility, strict.dualFeasibility) {
                await warn(
                    "the solution is optimal within the tolerances, but a violation of \(remaining) remains that pivoting at "
                        + "tighter tolerances could not remove: the problem is ill-conditioned")
            }
        }
        await warnIfIllConditioned()
    }

    /// Why `refine` falls back on the method's own answer although the basis is intact.
    static var vertexNotOptimal: String {
        "the vertex of the optimal basis, recomputed on a fresh factorization, is not optimal at the run's "
            + "tolerances and the refinement pass could not repair it"
    }

    /// Puts back an answer copied earlier in the run, iterates and all. The factorization is
    /// not touched: the caller knows whether it still belongs to the basis.
    mutating func reinstate(_ answer: Answer) {
        restoreTrueData()
        status = answer.status
        head = answer.head
        pos = answer.pos
        x = answer.x
        y = answer.y
        d = answer.d
        for k in 0..<m { dse[k] = 1 }
        dualWeightsStale = false
        resetPricingWeights()
        rebuildHash()
    }

    /// The refinement pass has no vertex of the optimal basis that it could accept. The
    /// iterates, which the caller has put back, are the answer as the method reached it on
    /// updated factors. It stands if it is an optimal point by `answerCheck`, with a warning;
    /// if not, the run has established nothing and says so instead of "optimal".
    mutating func standOnUpdatedAnswer(because reason: String) async throws {
        var check = answerCheck()
        if faults.rejectedAnswers > 0 {
            faults.rejectedAnswers -= 1
            check.holds = false
        }
        guard check.holds else {
            let message =
                "\(reason), and the answer reached on the updated factorization is not an optimal point when "
                + "measured without a factorization (primal violation \(check.primal), dual violation \(check.dual))"
            await warn(message)
            throw EngineFailure.numerical(message)
        }
        await warn(
            "\(reason); the answer is the one reached on the updated factorization, which is an optimal point "
                + "within the tolerances when measured without a factorization: the problem is badly scaled or "
                + "ill-conditioned")
    }

    /// The basis and the iterates of a run, as `refine` copies them.
    typealias Answer = (status: [BasisStatus], head: [Int32], pos: [Int32], x: [Double], y: [Double], d: [Double])

    /// Whether the iterates are an optimal point of the engine's problem by measures that need
    /// no factorization, with the largest primal and dual violation found.
    ///
    /// Primal: every structural column against its true bounds, and every row's activity
    /// Σ a_ij·x_j — summed from the columns, not read from the logical — against the row's
    /// true bounds. Dual: the reduced cost c_j − a_jᵀy of every column (y_i for the logical of
    /// row i), summed from the row duals and not read from `d`, against the sign its status
    /// allows; a basic column allows none.
    ///
    /// A violation is accepted up to the run's feasibility tolerance or, where that is larger,
    /// up to `refinementNoiseFactor` units of roundoff on the largest sum of magnitudes an
    /// activity (primal) or a reduced cost (dual) is computed from: the level below which
    /// `refine` takes a violation for arithmetic. A value that is not a number fails.
    func answerCheck() -> (holds: Bool, primal: Double, dual: Double) {
        let failed = (holds: false, primal: Double.infinity, dual: Double.infinity)
        for i in 0..<m where !y[i].isFinite { return failed }
        let a = lp.a
        var activity = [Double](repeating: 0, count: m)
        var activityTerms = [Double](repeating: 0, count: m)
        var primal = 0.0
        var dual = 0.0
        var primalScale = 0.0
        var dualScale = 0.0
        for j in 0..<n {
            let xj = x[j]
            var reduced = trueCost[j]
            var terms = Swift.abs(trueCost[j])
            for p in a.colStart[j]..<a.colStart[j + 1] {
                let i = Int(a.rowIndex[p])
                let value = a.values[p]
                activity[i] += value * xj
                activityTerms[i] += Swift.abs(value * xj)
                reduced -= value * y[i]
                terms += Swift.abs(value * y[i])
            }
            guard xj.isFinite, reduced.isFinite else { return failed }
            primal = Swift.max(primal, trueLower[j] - xj, xj - trueUpper[j])
            dual = Swift.max(dual, Self.signViolation(reduced, status[j]))
            dualScale = Swift.max(dualScale, terms)
        }
        for i in 0..<m {
            guard activity[i].isFinite else { return failed }
            primal = Swift.max(primal, trueLower[n + i] - activity[i], activity[i] - trueUpper[n + i])
            primalScale = Swift.max(primalScale, activityTerms[i])
            // The logical of row i is the column −e_i: its reduced cost is its cost plus y_i.
            dual = Swift.max(dual, Self.signViolation(trueCost[n + i] + y[i], status[n + i]))
            dualScale = Swift.max(dualScale, Swift.abs(trueCost[n + i]) + Swift.abs(y[i]))
        }
        let roundoff = Self.refinementNoiseFactor * Double.ulpOfOne
        let holds =
            primal <= Swift.max(tol.primalFeasibility, roundoff * primalScale)
            && dual <= Swift.max(tol.dualFeasibility, roundoff * dualScale)
        return (holds, primal, dual)
    }

    /// How far a reduced cost lies on the wrong side for a column of this status. A basic or
    /// free column allows no reduced cost, a fixed one any.
    static func signViolation(_ reduced: Double, _ status: BasisStatus) -> Double {
        switch status {
        case .atLower: return -reduced
        case .atUpper: return reduced
        case .basic, .free: return Swift.abs(reduced)
        case .fixed: return 0
        }
    }

    /// κ₁(B) of the current basis: the factorization's own estimate when it has one (dense LU),
    /// otherwise Hager's estimate of ‖B⁻¹‖₁ — a handful of solves with B and Bᵀ — times ‖B‖₁.
    func basisConditionEstimate() -> Double? {
        guard hasFactor, m > 0 else { return nil }
        if let own = factor.conditionEstimate() { return own }
        // ‖B‖₁: the largest absolute column sum (a logical column is −e_i).
        var norm = 0.0
        for k in 0..<m {
            let j = Int(head[k])
            var sum = 1.0
            if j < n {
                sum = 0
                for p in lp.a.colStart[j]..<lp.a.colStart[j + 1] { sum += Swift.abs(lp.a.values[p]) }
            }
            if sum > norm { norm = sum }
        }
        // Hager (1984), as refined by Higham: maximize ‖B⁻¹x‖₁ over the unit 1-norm ball.
        var v = [Double](repeating: 1 / Double(m), count: m)
        var inverseNorm = 0.0
        var lastIndex = -1
        for _ in 0..<5 {
            factor.ftran(&v)
            var sum = 0.0
            for i in 0..<m { sum += Swift.abs(v[i]) }
            guard sum.isFinite else { return nil }
            if sum <= inverseNorm { break }
            inverseNorm = sum
            for i in 0..<m { v[i] = v[i] >= 0 ? 1 : -1 }
            factor.btran(&v)
            var index = 0
            var largest = 0.0
            for i in 0..<m where Swift.abs(v[i]) > largest {
                largest = Swift.abs(v[i])
                index = i
            }
            if index == lastIndex { break }
            lastIndex = index
            for i in 0..<m { v[i] = 0 }
            v[index] = 1
        }
        let kappa = norm * inverseNorm
        return kappa.isFinite ? kappa : nil
    }

    /// Says so when the optimal basis is too ill-conditioned for the values to be accurate to
    /// the tolerance: an error of about κ·ε in the basic variables.
    mutating func warnIfIllConditioned() async {
        guard hasFactor, factor.updatesSinceRefactor == 0, let kappa = basisConditionEstimate(), kappa.isFinite else { return }
        guard kappa * Double.ulpOfOne * 10 > tol.primalFeasibility else { return }
        await warn(
            "the optimal basis is ill-conditioned (condition estimate \(kappa)): the values may be wrong by about "
                + "\(kappa * Double.ulpOfOne) relative")
    }

    /// The primal method as a clean-up pass: no new perturbation may start inside it, or the
    /// clean-up would never end (rule L6).
    mutating func runPrimalCleanup(iterationLimit: Int, gate: inout WorkGate) async throws -> SimplexOutcome.Status {
        let saved = suppressPerturbation
        suppressPerturbation = true
        defer { suppressPerturbation = saved }
        let status = try await runPrimal(iterationLimit: iterationLimit, gate: &gate)
        if boundsPerturbed { removeBoundPerturbation() }
        return status
    }

    /// The dual method from a start that need not be dual feasible.
    ///
    /// Boxed columns flip to the bound their reduced cost wants. If that is not enough and
    /// the start is primal feasible, the primal method takes over (it needs no phase 1).
    /// Otherwise dual phase 1 solves the boxed subproblem (`runDualPhaseOne`, specification
    /// v0.2 §4.5), within the run's iteration cap. From a basis it leaves dual feasible the
    /// dual method goes on, with the run's cutoff. A basis it leaves dual infeasible goes to
    /// the primal method, which decides: that result is no claim about the problem.
    ///
    /// The subproblem has a budget of its own, `phaseOneBudgetFactor` × (m + n) iterations
    /// counted from the call, which a test's hook (`faults.phaseOneIterationLimit`) replaces.
    /// If it stops at that with iterations of the run's cap left, the start falls back as it
    /// was before phase 1 existed, with a warning, once in a run: the basis the start was
    /// entered with is put back and factored again, the ±1e6 boxes go on, the dual method runs
    /// inside them, they are removed, and the primal method cleans up, unless the run inside
    /// them reaches the cap itself. If the subproblem stops at the run's cap, the start ends at
    /// the limit, in the state phase 1 left: nothing could continue, and nothing falls back.
    mutating func runDualFromAnyStart(cutoff: Double?, cap: Int, gate: inout WorkGate) async throws -> SimplexOutcome.Status {
        if !hasFactor { try refactorize() }
        computePrimals()
        await computeDualsAsync()
        phase1Pricing = false
        let restored = restoreDualFeasibilityByFlipping()
        if restored.flipped { computePrimals() }
        if restored.remaining <= tol.dualFeasibility {
            return try await runDual(iterationLimit: cap, cutoff: cutoff, gate: &gate)
        }
        if primalInfeasibility().max == 0 {
            return try await runPrimal(iterationLimit: cap, gate: &gate)
        }
        // Phase 1 puts its boxes in place of the working bounds and leaves the true ones
        // behind: a perturbation of the bounds that an earlier pass left is taken off first.
        if boundsPerturbed { removeBoundPerturbation() }
        // Phase 1's own budget, counted from the call, which a test's hook replaces; the run's
        // cap is the limit when less of it is left (and when none is: no `cap − iterations`
        // is formed then, which a negative cap would overflow).
        let budget = faults.phaseOneIterationLimit ?? Self.phaseOneBudgetFactor * (m + n)
        var limit = cap
        if iterations < cap, budget < cap - iterations {
            limit = iterations + Swift.max(budget, 0)
        }
        // The start as phase 1 is given it, copied as `refine` copies an answer, so that the
        // fallback can begin where the start before phase 1 began.
        let entered: Answer = (status: status, head: head, pos: pos, x: x, y: y, d: d)
        switch try await runDualPhaseOne(iterationLimit: limit, gate: &gate) {
        case .dualFeasible:
            return try await runDual(iterationLimit: cap, cutoff: cutoff, gate: &gate)
        case .dualInfeasible:
            return try await runPrimal(iterationLimit: cap, gate: &gate)
        case .iterationLimit:
            if iterations >= cap { return .iterationLimit }
            // Stopped by its budget: the fallback starts from the basis the start was entered
            // with, not from where the subproblem stopped, whose basis can stall the dual method
            // inside the boxes as well (netlib `israel`, STB-05.7). The basis is factored again,
            // as the start factors it (a refusal is repaired by `refactorize`), and its values,
            // reduced costs and flips are those of the start.
            reinstate(entered)
            hasFactor = false
            try refactorize()
            computePrimals()
            await computeDualsAsync()
            if restoreDualFeasibilityByFlipping().flipped { computePrimals() }
            if artificialBoundInstalls == 0 {
                await warn("dual phase 1 hit its iteration limit; continuing with artificial bounds")
            }
        }
        installArtificialBounds()
        let boxed = try await runDual(iterationLimit: cap, cutoff: nil, gate: &gate)
        removeArtificialBounds()
        if costsPerturbed {
            cost = trueCost
            costsPerturbed = false
        }
        // What the run inside the boxes left is that of their bounds and of its costs: the
        // values and the reduced costs are those of the true data again, as at phase 1's end.
        if !hasFactor {
            try refactorize()
            computePrimals()
        }
        await computeDualsAsync()
        switch boxed {
        case .optimal, .infeasible:
            // "Infeasible inside the box" proves nothing about the real problem; the primal
            // method decides, and usually needs only a few iterations.
            return try await runPrimal(iterationLimit: cap, gate: &gate)
        default:
            return boxed
        }
    }

    /// What the run does with an "infeasible" it cannot prove: it starts again from the
    /// all-logical basis with the other method, under the same iteration cap and gate. The
    /// true bounds stay as they are (a branch-and-bound node keeps its bound changes); only
    /// the basis and the counters of the safeguards start afresh.
    mutating func secondOpinion(
        after method: Simplex.Method, cutoff: Double?, cap: Int, gate: inout WorkGate
    ) async throws -> SimplexOutcome.Status {
        let other: Simplex.Method = method == .primal ? .dual : .primal
        await warn(
            "the \(method) method concluded infeasibility with a dual ray that does not prove it; "
                + "the \(other) method decides, from the all-logical basis")
        restoreTrueData()
        lastPrimalRay = nil
        lastDualRay = nil
        consecutiveResidualFailures = 0
        blandRemaining = 0
        fragilePivots = 0
        clearTaboo()
        installSlackBasis()
        return try await drive(method: other, cutoff: cutoff, cap: cap, gate: &gate)
    }

    /// By how much the pivot tolerance is raised for the run that repeats an "unbounded" whose
    /// ray failed the check (specification v0.2 §4.1): a ratio test then passes over entries
    /// ten times larger, so the pivots that run takes rest on larger entries.
    static var unverifiedRayPivotFactor: Double { SimplexConstants.unverifiedRayPivotFactor }

    /// What the run does with an "unbounded" whose ray fails the check on the problem as given
    /// (specification v0.2 §4.1): `method` once more from the basis the claim was made on,
    /// factored afresh, with the pivot tolerance raised tenfold for that pass alone. The bounds
    /// stay as they are (a branch-and-bound node keeps its bound changes), the counters of the
    /// safeguards start afresh, and the iteration cap and the gate are the run's.
    ///
    /// The raised tolerance is set beside `Tolerances.consistent`, which keeps a pivot
    /// tolerance at or below the feasibility tolerances and would undo it. It is put back
    /// however the pass ends, a stop signal and a failure included: a branch-and-bound worker
    /// runs its next node on this engine.
    ///
    /// "From the same basis" is where the method starts. Every "unbounded" is concluded by the
    /// primal method; a run of the dual method reaches it through that method's own start
    /// (`runDualFromAnyStart`), which the second pass goes through again: it may move boxed
    /// columns to the bound their reduced cost asks for before the primal method takes over.
    mutating func repeatUnbounded(
        method: Simplex.Method, cutoff: Double?, cap: Int, gate: inout WorkGate
    ) async throws -> SimplexOutcome.Status {
        restoreTrueData()
        lastPrimalRay = nil
        consecutiveResidualFailures = 0
        blandRemaining = 0
        fragilePivots = 0
        clearTaboo()
        let entry = tol
        tol.pivot = Self.unverifiedRayPivotFactor * entry.pivot
        defer { tol = entry }
        await warn(
            "the \(method) method concluded that the problem is unbounded with a ray that does not pass the check "
                + "on the problem as given (CompiledLP.rayCheck); it runs once more from the same basis, factored "
                + "afresh, with a pivot tolerance of \(tol.pivot)")
        if faults.stopInsideUnboundedRetry { throw StopSignal.cancelled }
        try refactorize()
        return try await drive(method: method, cutoff: cutoff, cap: cap, gate: &gate)
    }

    /// Whether the run's dual ray, or its negative, is a Farkas certificate of the engine's
    /// problem under its true bounds (`CompiledLP.farkasCheck`); the certifying sign is kept.
    /// The engine's problem is the caller's up to scaling by powers of two, which leaves the
    /// certificate's value unchanged.
    mutating func certifyInfeasibility() -> Bool {
        if faults.rejectedCertificates > 0 {
            faults.rejectedCertificates -= 1
            return false
        }
        guard let ray = lastDualRay else { return false }
        if CompiledLP.farkasCheck(ray, matrix: lp.a, lower: trueLower, upper: trueUpper).certifies { return true }
        let negated = ray.map { -$0 }
        guard CompiledLP.farkasCheck(negated, matrix: lp.a, lower: trueLower, upper: trueUpper).certifies else {
            return false
        }
        lastDualRay = negated
        return true
    }

    /// `given`, when it is a problem before scaling: one that carries scale factors of its own
    /// is not. The engine's copy composes such factors with its own, and an outcome's values
    /// are in the space before all of them, which is not that problem's.
    var problemBeforeScaling: CompiledLP? {
        guard let given, given.scaling == nil else { return nil }
        return given
    }

    /// The problem a claim of this engine is checked on (specification v0.2 §4.1): the one
    /// before scaling under the bounds the engine holds now, the columns `applyBoundChanges`
    /// sets for a branch-and-bound node and any row a face holds while it is in place. The
    /// engine keeps its bounds in the scaled space; the scale factors are powers of two, so
    /// a bound comes back as it was given, unless scaling it overflowed, and then the engine
    /// holds none. Without a problem before scaling it is `lp` under those bounds, in the
    /// engine's own space. A problem that has not the engine's shape is returned as it is.
    func problemAsGiven() -> CompiledLP {
        let before = problemBeforeScaling
        let base = before ?? lp
        guard !modifiedColumns.isEmpty, base.n == n, base.m == m else { return base }
        let scaling = before == nil ? nil : lp.scaling
        var xl = base.xl
        var xu = base.xu
        var rl = base.rl
        var ru = base.ru
        var rowsChanged = false
        for column in modifiedColumns {
            let j = Int(column)
            if j < n {
                let factor = scaling?.columns[j] ?? 1
                xl[j] = trueLower[j] * factor
                xu[j] = trueUpper[j] * factor
            } else {
                let factor = scaling?.rows[j - n] ?? 1
                rl[j - n] = trueLower[j] / factor
                ru[j - n] = trueUpper[j] / factor
                rowsChanged = true
            }
        }
        let held = base.withColumnBounds(xl: xl, xu: xu)
        return rowsChanged ? held.withRowBounds(rl: rl, ru: ru) : held
    }

    /// Whether the ray of `outcome` passes the check of an "unbounded" claim on the problem as
    /// given (specification v0.2 §4.1): `CompiledLP.rayCheck`, at the strategy's dual
    /// feasibility tolerance, on `problemAsGiven()`. This is the ray's half of the
    /// certificate. The point the run ended on is not read, and a ray proves nothing without
    /// a feasible point (`verification/lean/RayCheck.lean`, `j3_the_ray_alone_proves_nothing`).
    ///
    /// An outcome's ray is unscaled, which is the space of the problem before scaling. An
    /// engine without one checks on its own scaled copy, where the same direction is the ray
    /// divided by the column factors: an exact ray is one in both spaces
    /// (`exactRay_unscale_iff`), but the tolerance is not the same in both
    /// (`h7a_passes_scaled_fails_given`, `h7b_fails_scaled_passes_given`), so the answer of
    /// such an engine is that of its scaled copy. The bounds the engine holds count: a ray of
    /// the root's problem need not be one of a node's (`i2_ray_of_the_root_not_of_the_node`).
    ///
    /// False for an outcome that is not `.unbounded` or carries no ray, and for a problem
    /// before scaling that has not the engine's shape. `faults.rejectedRays` makes the next
    /// checks answer false whatever they are asked, before anything is read.
    ///
    /// A ray that the check refuses for the size of its fall alone is looked at once more with no
    /// tolerance (`CompiledLP.provingRay`). Where the whole numbers beside it hold exactly the
    /// claim is proved, and they become the engine's ray, the one the run returns. With
    /// `inWholeNumbers` false this is left out: a run under a cutoff or an iteration limit is one
    /// of a search, which tries a node again whose claim is withdrawn and drops one that ends
    /// unbounded (`findingANodeThatClaimsUnboundedIsDroppedAndTheSearchGoesOn`).
    package mutating func unboundedIsVerified(_ outcome: SimplexOutcome, inWholeNumbers: Bool = true) -> Bool {
        if faults.rejectedRays > 0 {
            faults.rejectedRays -= 1
            return false
        }
        guard outcome.isUnbounded, var ray = outcome.primalRay else { return false }
        let problem = problemAsGiven()
        guard problem.n == n, problem.m == m else { return false }
        if problemBeforeScaling == nil, let scaling = lp.scaling { ray = scaling.scalePrimal(ray) }
        let tolerance = config.tolerances.dualFeasibility
        if problem.rayCheck(ray, tolerance: tolerance) == nil { return true }
        guard inWholeNumbers, let proof = problem.provingRay(from: ray, tolerance: tolerance) else { return false }
        // The engine keeps its ray in its own space; the scale factors are powers of two.
        lastPrimalRay = problemBeforeScaling == nil ? proof : lp.scaling?.scalePrimal(proof) ?? proof
        return true
    }

    /// Leaves the engine on true data and packs the final state.
    ///
    /// A run that leaves its costs perturbed or shifted (it stopped, failed or proved nothing
    /// before the perturbation was taken off) is concluded on the true costs: once they are
    /// back, the multipliers and the reduced costs are recomputed for them on the factors the
    /// engine holds, so that `y`, `d`, the checked bound made from `y` and `dualFeasible` are
    /// those of the true costs (review of group STB-06, finding 2). A basis dual feasible for
    /// the perturbed costs need not be so for the true ones
    /// (`verification/lean/StartPerturbation.lean`, `perturbed_optimum_need_not_be_true_optimum`).
    /// Without factors nothing is recomputed, and reduced costs of the perturbed costs vouch
    /// for nothing: the outcome is not called dual feasible. Phase-1 reduced costs do not read
    /// the costs and are left as they are. A run that ends optimal or at a cutoff has no
    /// perturbation left here and pays nothing.
    ///
    /// A run on moved row sides (`decideOnMovedSides`) is packed with them, its point, its duals
    /// and its bound being those of that relaxation, and the rows get their sides back after it. A
    /// nonbasic row that has one side for both is named fixed in the basis, as it is in any run.
    mutating func conclude(_ status: SimplexOutcome.Status) -> SimplexOutcome {
        // True while `y` and `d` belong to costs that are not the true ones.
        var dualsOfOtherCosts = false
        if boundsPerturbed || artificialBounds || phaseOneBounds || costsPerturbed {
            let costsWerePerturbed = costsPerturbed
            restoreTrueData()
            if hasFactor {
                computePrimals()
                if costsWerePerturbed && !phase1Pricing { computeDuals() }
            } else {
                dualsOfOtherCosts = costsWerePerturbed
            }
        }
        let primalFeasible: Bool
        switch status {
        case .optimal, .unbounded: primalFeasible = true
        case .infeasible, .numericalFailure: primalFeasible = false
        default: primalFeasible = hasFactor && holdsAFeasiblePoint()
        }
        let dualFeasible: Bool
        switch status {
        case .optimal: dualFeasible = true
        case .cutoff: dualFeasible = true
        case .iterationLimit, .stopped:
            // The dual method keeps its basis dual feasible throughout; the primal method
            // only reaches that at optimality.
            dualFeasible = lastMethod == .dual && !phase1Pricing && !dualsOfOtherCosts
                && dualInfeasibility() <= tol.dualFeasibility
        default: dualFeasible = false
        }
        var outcome = makeOutcome(status, dualFeasible: dualFeasible, primalFeasible: primalFeasible)
        claimAsStored = nil
        if !sidesAsGiven.isEmpty {
            putSidesBack()
            for j in n..<total where outcome.basis.status[j] != .basic && trueLower[j] == trueUpper[j] {
                outcome.basis.status[j] = .fixed
            }
        }
        lastOutcome = outcome
        return outcome
    }

    /// Whether the point a stopped run holds is feasible: its columns within their bounds and its
    /// values on the rows. The bounds are read from the values the pivots left, and those can be
    /// wrong: an iteration limit or a stop signal ends a loop before a residual check that is
    /// due (`residualCheckDue`), and a solve can go wrong without making one due (§13.17 item 77
    /// (b)). So the values are measured before they are called feasible, by the residual check's
    /// own measure; when they miss the rows they are computed again, once and on the factors the
    /// engine holds, and judged anew. A point that is not within its bounds is not measured, so
    /// a run of the dual method that is stopped on its way pays nothing. A check that is due
    /// stays due for the next run.
    mutating func holdsAFeasiblePoint() -> Bool {
        guard primalInfeasibility().max == 0, boundsRespected() else { return false }
        if residualIsAcceptable() { return true }
        computePrimals()
        return primalInfeasibility().max == 0 && residualIsAcceptable()
    }

    /// The first column or row whose true bounds (the problem's, with every applied bound
    /// change) cross by `CompiledLP.boundsCross`, described for a warning; `nil` when none
    /// does. The bounds are judged unscaled, as the caller gave them: the scale factors are
    /// powers of two, so unscaling is exact.
    func crossedTrueBound() -> String? {
        let tolerance = config.tolerances.primalFeasibility
        for j in 0..<total
        where trueLower[j] > trueUpper[j] || trueLower[j] == .infinity || trueUpper[j] == -.infinity {
            let factor = j < n ? (lp.scaling?.columns[j] ?? 1) : 1 / (lp.scaling?.rows[j - n] ?? 1)
            let lo = trueLower[j] * factor
            let up = trueUpper[j] * factor
            guard CompiledLP.boundsCross(lower: lo, upper: up, tolerance: tolerance) else { continue }
            let name = j < n ? "column \(lp.names.column(j))" : "row \(lp.names.row(j - n))"
            return "\(name) has lower bound \(lo) above upper bound \(up)"
        }
        return nil
    }

    /// Whether every nonbasic column sits within its true bounds (it does unless a run was
    /// interrupted in an unusual state).
    func boundsRespected() -> Bool {
        let feasibility = tol.primalFeasibility
        for j in 0..<total where pos[j] < 0 {
            if x[j] < trueLower[j] - feasibility || x[j] > trueUpper[j] + feasibility { return false }
        }
        return true
    }
}
