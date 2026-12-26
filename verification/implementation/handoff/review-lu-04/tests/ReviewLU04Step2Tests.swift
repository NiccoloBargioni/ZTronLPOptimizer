// Review of step LU-04.2 (`eliminate`, the first half: the pivot, the U row, the eta, the
// counts, the queues) of the sparse LU factorization.
// The review found nothing that needs a red test, so there is no finding suite.
// `ReviewLU04Step2ConfirmationTests`: what the review checked and found sound that
// `SparseLUTests` does not pin, and the tests that kill the mutants that suite lets pass.

import Testing
import ZTronLPCore
@testable import ZTronLPNumerics
import ZTronLPTestSupport

private typealias StepWorkspace = SparseLU.Workspace

// MARK: - Helpers of this file

/// Every stored field of the workspace as text, whatever fields it has: a `Double` is written
/// so that it reads back, −0 differs from 0, and a NaN equals a NaN. Two workspaces are the
/// same state when their texts are equal.
private func stepState(_ workspace: StepWorkspace) -> String {
    Mirror(reflecting: workspace).children.map { "\($0.label ?? "?"): \($0.value)" }.joined(separator: "\n")
}

/// The fields of two states that differ, by name.
private func stepDifferences(_ a: StepWorkspace, _ b: StepWorkspace) -> [String] {
    zip(Mirror(reflecting: a).children, Mirror(reflecting: b).children).compactMap { one, other in
        "\(one.value)" == "\(other.value)" ? nil : (one.label ?? "?")
    }
}

/// A random active matrix of order 2 to 9 with what the invariant allows and the build does
/// not make: the entries of a row and the rows of a list in any order, lists that name rows
/// without an entry and rows twice, and (with `odd`) stored zeros of both signs and NaNs.
private func stepRandom(seed: UInt64, odd: Bool) -> StepWorkspace {
    var rng = SeededGenerator(seed: seed)
    let m = 2 + Int(rng.next() % 8)
    let density = [0.2, 0.35, 0.6][Int(rng.next() % 3)]
    var built = StepWorkspace(m: m)
    for i in 0..<m {
        for p in 0..<m where rng.chance(density) {
            var value = Double(1 + Int(rng.next() % 9)) / Double(1 + Int(rng.next() % 7))
            if rng.chance(0.5) { value = -value }
            if odd && rng.chance(0.12) { value = [0, -0.0, .nan][Int(rng.next() % 3)] }
            built.rows[i].append(StepWorkspace.Entry(position: Int32(p), value: value))
            built.positionRows[p].append(Int32(i))
            built.rowCount[i] += 1
            built.colCount[p] += 1
            built.largest = max(built.largest, value.magnitude)
        }
    }
    for p in 0..<m {
        // Stale names (no entry behind them) and second names.
        for i in 0..<m where rng.chance(0.2) { built.positionRows[p].append(Int32(i)) }
        built.positionRows[p].shuffle(using: &rng)
    }
    for i in 0..<m { built.rows[i].shuffle(using: &rng) }
    return built
}

/// What breaks the counts of the invariant: `rowCount` and `colCount` against the entries.
private func stepCountsAreWrong(_ workspace: StepWorkspace) -> Bool {
    var held = [Int](repeating: 0, count: workspace.m)
    for row in workspace.rows { for entry in row { held[Int(entry.position)] += 1 } }
    return workspace.rowCount != workspace.rows.map(\.count) || workspace.colCount != held
}

extension SparseLU.Workspace {
    /// `pivotRowSingleton` as group LU-02 left it, word for word (before step LU-04.2 moved its
    /// body into `takePivot` and its queueing behind the loop).
    fileprivate mutating func rowSingletonBeforeLU04(_ i: Int32, floor: Double) -> Bool {
        let row = Int(i)
        guard rowActive[row], rowCount[row] == 1, rows[row].count == 1 else { return false }
        let pivot = rows[row][0]
        let position = Int(pivot.position)
        guard positionActive[position], Self.canBePivot(pivot.value, floor: floor) else { return false }
        var eta = Eta(pivotRow: i, rows: [], multipliers: [])
        for k in positionRows[position] where k != i && rowActive[Int(k)] {
            let other = Int(k)
            guard let slot = rows[other].firstIndex(where: { $0.position == pivot.position }) else { continue }
            eta.rows.append(k)
            eta.multipliers.append(rows[other][slot].value / pivot.value)
            rows[other].remove(at: slot)
            rowCount[other] -= 1
            colCount[position] -= 1
            if rowCount[other] == 1 { rowQueue.append(k) }
        }
        pivots.append(Pivot(row: i, position: pivot.position, value: pivot.value))
        lEtas.append(eta)
        uRows.append([pivot])
        rowActive[row] = false
        positionActive[position] = false
        rows[row] = []
        rowCount[row] = 0
        colCount[position] -= 1
        return true
    }
}

@Suite struct ReviewLU04Step2ConfirmationTests {
    /// `pivotRowSingleton` is the function group LU-02 left, state for state: every stored
    /// field and the order inside both queues, on every row of random workspaces (stale and
    /// second names, shuffled lists, stored zeros, NaNs) after 0 to 3 elimination steps, with
    /// the floor 0 and a floor that some of the singletons do not reach.
    /// It pins the order in which one pivot queues several rows, which no test of
    /// `SparseLUTests` does (the mutant that queues them in reverse passes there).
    @Test func theRowSingletonIsTheFunctionOfGroupLU02StateForState() {
        var taken = 0
        var refused = 0
        var queuedByOnePivot = 0
        var stale = 0
        for seed in 0..<120 {
            var workspace = stepRandom(seed: UInt64(42_000 + seed), odd: seed % 2 == 1)
            for _ in 0..<4 {
                for i in 0..<workspace.m {
                    for floor in [0, 1.0] {
                        var now = workspace
                        var before = workspace
                        let nowTook = now.pivotRowSingleton(Int32(i), floor: floor)
                        let beforeTook = before.rowSingletonBeforeLU04(Int32(i), floor: floor)
                        let different = stepDifferences(now, before)
                        #expect(nowTook == beforeTook && different == [], "seed \(seed), row \(i), floor \(floor)")
                        if nowTook {
                            taken += 1
                            let queued = now.rowQueue.count - workspace.rowQueue.count
                            queuedByOnePivot = max(queuedByOnePivot, queued)
                            if let eta = now.lEtas.last, let pivot = now.pivots.last,
                                eta.rows.count + 1 < workspace.positionRows[Int(pivot.position)].count
                            { stale += 1 }
                        } else if workspace.rowActive[i] && workspace.rowCount[i] == 1 {
                            refused += 1
                        }
                    }
                }
                guard let next = workspace.choosePivot(singularityTolerance: 0) else { break }
                workspace.eliminate(row: next.row, position: next.position)
            }
        }
        #expect(taken > 100 && refused > 20 && queuedByOnePivot >= 2 && stale > 20, "\(taken) \(refused) \(queuedByOnePivot) \(stale)")
    }

    /// The records and the queues of `eliminate` against their definition, on every entry of
    /// random workspaces after 0 to 3 steps: the pivot; the U row, the row as it stood, bit
    /// for bit and in its order; the eta, `a_kj / a_ij` once for every other active row with an
    /// entry in j (a stored zero too: multiplier 0 or −0), in the order in which the list first
    /// names them, and no stale, second or inactive name; no active row keeps an entry in j;
    /// the counts; and the queues, which gain the active positions of the U row left with one
    /// entry, in its order, then the rows of the eta left with one, in its order.
    /// Two mutants that pass `SparseLUTests` fail here: the rows of the eta queued in reverse,
    /// and the eta in ascending row order instead of the order of the list.
    @Test func theRecordsAndTheQueuesOfAStepAreTheirDefinition() {
        var steps = 0
        var mostRowsQueued = 0
        var mostPositionsQueued = 0
        var descendingEtas = 0
        var zeroMultipliers = 0
        for seed in 0..<250 {
            var workspace = stepRandom(seed: UInt64(43_000 + seed), odd: seed % 2 == 1)
            for _ in 0..<4 {
                for i in 0..<workspace.m where workspace.rowActive[i] {
                    for slot in workspace.rows[i].indices {
                        let pivot = workspace.rows[i][slot]
                        var expectedRows: [Int32] = []
                        var expectedMultipliers: [Double] = []
                        for k in workspace.positionRows[Int(pivot.position)] where Int(k) != i && !expectedRows.contains(k) {
                            guard let value = workspace.entry(row: k, position: pivot.position) else { continue }
                            expectedRows.append(k)
                            expectedMultipliers.append(value / pivot.value)
                        }
                        var after = workspace
                        guard after.eliminate(row: Int32(i), position: pivot.position) else { continue }
                        steps += 1
                        let t = workspace.pivots.count
                        var wrong: [String] = []
                        if after.pivots.count != t + 1 || after.lEtas.count != t + 1 || after.uRows.count != t + 1 { wrong.append("one record each") }
                        if "\(after.pivots[t])" != "\(StepWorkspace.Pivot(row: Int32(i), position: pivot.position, value: pivot.value))" { wrong.append("pivot") }
                        if "\(after.uRows[t])" != "\(workspace.rows[i])" { wrong.append("U row") }
                        let eta = after.lEtas[t]
                        if eta.pivotRow != Int32(i) || eta.rows != expectedRows { wrong.append("rows of the eta") }
                        if "\(eta.multipliers)" != "\(expectedMultipliers)" { wrong.append("multipliers") }
                        if after.rowActive[i] || after.positionActive[Int(pivot.position)] || !after.rows[i].isEmpty { wrong.append("still active") }
                        if after.rows.contains(where: { $0.contains { $0.position == pivot.position } }) { wrong.append("an entry left in the position") }
                        if stepCountsAreWrong(after) { wrong.append("counts") }
                        let positions = workspace.rows[i].map(\.position).filter { q in
                            q != pivot.position && after.rows.count(where: { $0.contains { $0.position == q } }) == 1
                        }
                        let rows = expectedRows.filter { after.rows[Int($0)].count == 1 }
                        if after.positionQueue != workspace.positionQueue + positions { wrong.append("positionQueue") }
                        if after.rowQueue != workspace.rowQueue + rows { wrong.append("rowQueue") }
                        #expect(wrong == [], "seed \(seed), pivot (\(i), \(pivot.position)) as number \(t)")
                        mostRowsQueued = max(mostRowsQueued, rows.count)
                        mostPositionsQueued = max(mostPositionsQueued, positions.count)
                        if expectedRows != expectedRows.sorted() { descendingEtas += 1 }
                        zeroMultipliers += eta.multipliers.count(where: { $0 == 0 })
                    }
                }
                guard let next = workspace.choosePivot(singularityTolerance: 0) else { break }
                workspace.eliminate(row: next.row, position: next.position)
            }
        }
        #expect(steps > 1000 && mostRowsQueued >= 2 && mostPositionsQueued >= 2, "\(steps) \(mostRowsQueued) \(mostPositionsQueued)")
        #expect(descendingEtas > 100 && zeroMultipliers > 50, "\(descendingEtas) \(zeroMultipliers)")
    }

    /// `eliminate` accepts exactly the active entries `canBePivot` accepts, at every (row,
    /// position) and at the floors 0, one entry's own magnitude (accepted) and the next
    /// number above it (refused); a refusal changes no stored field.
    @Test func aStepIsRefusedExactlyWhereThereIsNoPivotAndThenChangesNothing() {
        var accepted = 0
        var refused = 0
        for seed in 0..<40 {
            var workspace = stepRandom(seed: UInt64(44_000 + seed), odd: true)
            for _ in 0..<2 {
                let state = stepState(workspace)
                for i in 0..<workspace.m {
                    for p in 0..<workspace.m {
                        let value = workspace.entry(row: Int32(i), position: Int32(p))
                        let own = value.map { $0.isNaN ? 1 : $0.magnitude } ?? 1
                        for floor in [0, own, own.nextUp] {
                            var trial = workspace
                            let took = trial.eliminate(row: Int32(i), position: Int32(p), floor: floor)
                            let can = value.map { $0.magnitude > 0 && $0.magnitude >= floor } ?? false
                            #expect(took == can, "seed \(seed), (\(i), \(p)), floor \(floor)")
                            if took {
                                accepted += 1
                            } else {
                                refused += 1
                                #expect(stepState(trial) == state, "seed \(seed), (\(i), \(p)), floor \(floor): a refusal")
                            }
                        }
                    }
                }
                guard let next = workspace.choosePivot(singularityTolerance: 0) else { break }
                workspace.eliminate(row: next.row, position: next.position)
            }
        }
        #expect(accepted > 500 && refused > 1000, "\(accepted) \(refused)")
    }

    /// "Value for value" of the doc comment of `eliminate`, on more than the two triangles: on
    /// the one entry of a row it is `pivotRowSingleton`, on the one entry of a position
    /// `pivotPositionSingleton`, every stored field equal, both queues and the scatter too.
    @Test func aStepOnASingletonIsTheSingletonPivotOnRandomWorkspaces() {
        var rowPivots = 0
        var positionPivots = 0
        for seed in 0..<400 {
            var workspace = stepRandom(seed: UInt64(45_000 + seed), odd: seed % 2 == 1)
            for _ in 0..<4 {
                for i in 0..<workspace.m where workspace.rowActive[i] {
                    for entry in workspace.rows[i] {
                        let ofRow = workspace.rowCount[i] == 1
                        let ofPosition = workspace.colCount[Int(entry.position)] == 1
                        guard ofRow || ofPosition else { continue }
                        var step = workspace
                        let took = step.eliminate(row: Int32(i), position: entry.position)
                        if ofRow {
                            var single = workspace
                            let pivoted = single.pivotRowSingleton(Int32(i))
                            #expect(took == pivoted && stepDifferences(step, single) == [], "seed \(seed), row \(i)")
                            if took { rowPivots += 1 }
                        }
                        if ofPosition {
                            var single = workspace
                            let pivoted = single.pivotPositionSingleton(entry.position)
                            #expect(took == pivoted && stepDifferences(step, single) == [], "seed \(seed), position \(entry.position)")
                            if took { positionPivots += 1 }
                        }
                    }
                }
                guard let next = workspace.choosePivot(singularityTolerance: 0) else { break }
                workspace.eliminate(row: next.row, position: next.position)
            }
        }
        #expect(rowPivots > 300 && positionPivots > 300, "\(rowPivots) \(positionPivots)")
    }
}
