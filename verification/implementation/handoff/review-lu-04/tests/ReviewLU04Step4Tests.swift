// Review of step LU-04.4 (the drops of an elimination step): the findings as bare failing
// tests, and a green test for each thing that was checked and found sound and that the
// group's own tests do not pin.

import Testing
import ZTronLPCore
import ZTronLPTestSupport
@testable import ZTronLPNumerics

private typealias DropWorkspace = SparseLU.Workspace

/// A workspace from rows of (position, value), in the order given; zeros are kept as given.
private func r4Built(_ rows: [[(Int32, Double)]]) -> DropWorkspace {
    var built = DropWorkspace(m: rows.count)
    for (i, row) in rows.enumerated() {
        for (position, value) in row {
            built.rows[i].append(DropWorkspace.Entry(position: position, value: value))
            built.positionRows[Int(position)].append(Int32(i))
            built.rowCount[i] += 1
            built.colCount[Int(position)] += 1
            built.largest = max(built.largest, value.magnitude)
        }
    }
    return built
}

/// A workspace from dense rows; a zero is no entry.
private func r4Built(dense: [[Double]]) -> DropWorkspace {
    r4Built(dense.map { row in row.enumerated().filter { $0.element != 0 }.map { (Int32($0.offset), $0.element) } })
}

/// The rows of B from the factors and from what is still active (E1 read backwards).
private func r4Recovered(_ w: DropWorkspace) -> [[Double]] {
    var recovered = w.denseMatrix()
    for (t, pivot) in w.pivots.enumerated() {
        for entry in w.uRows[t] {
            let p = Int(entry.position)
            recovered[Int(pivot.row)][p] += entry.value
            for (k, multiplier) in zip(w.lEtas[t].rows, w.lEtas[t].multipliers) {
                recovered[Int(k)][p] += multiplier * entry.value
            }
        }
    }
    return recovered
}

private func r4LargestDifference(_ a: [[Double]], _ b: [[Double]]) -> Double {
    var worst = 0.0
    for i in a.indices {
        for p in a[i].indices { worst = max(worst, (a[i][p] - b[i][p]).magnitude) }
    }
    return worst
}

/// `ftran` as §5.3 writes it, on a complete factorization.
private func r4Solve(_ w: DropWorkspace, _ rhs: [Double]) -> [Double] {
    var y = rhs
    var x = [Double](repeating: 0, count: w.m)
    for eta in w.lEtas {
        for (k, multiplier) in zip(eta.rows, eta.multipliers) { y[Int(k)] -= multiplier * y[Int(eta.pivotRow)] }
    }
    for (t, pivot) in w.pivots.enumerated().reversed() {
        var sum = y[Int(pivot.row)]
        for entry in w.uRows[t] where entry.position != pivot.position { sum -= entry.value * x[Int(entry.position)] }
        x[Int(pivot.position)] = sum / pivot.value
    }
    return x
}

/// max |B·x − rhs|.
private func r4Residual(_ b: [[Double]], _ x: [Double], _ rhs: [Double]) -> Double {
    var worst = 0.0
    for i in b.indices {
        var sum = -rhs[i]
        for p in b.indices { sum += b[i][p] * x[p] }
        worst = max(worst, sum.magnitude)
    }
    return worst
}

/// Well conditioned matrices with fill: 4 to 9 on the diagonal, about six entries of at most
/// 1 beside it in a row; orders 10, 30 and 60, three each.
private func r4DominantFamily() -> [[[Double]]] {
    var family: [[[Double]]] = []
    for m in [10, 30, 60] {
        for seed in 0..<3 {
            var rng = SeededGenerator(seed: UInt64(900 + seed))
            var dense = [[Double]](repeating: [Double](repeating: 0, count: m), count: m)
            for i in 0..<m {
                for p in 0..<m {
                    if i == p {
                        dense[i][p] = rng.uniform(in: 4...9)
                    } else if rng.chance(6 / Double(m)) {
                        dense[i][p] = rng.uniform(in: -1...1)
                    }
                }
            }
            family.append(dense)
        }
    }
    return family
}

private func r4Scaled(_ b: [[Double]], by factor: Double) -> [[Double]] { b.map { $0.map { $0 * factor } } }

/// Entries of −1, 0 and 1 with a full diagonal.
private func r4Signs(order m: Int, density: Double, seed: UInt64) -> [[Double]] {
    var rng = SeededGenerator(seed: seed)
    var dense = [[Double]](repeating: [Double](repeating: 0, count: m), count: m)
    for i in 0..<m {
        for p in 0..<m where i == p || rng.chance(density) { dense[i][p] = rng.chance(0.5) ? 1 : -1 }
    }
    return dense
}

/// Rows of consecutive ones (the rows of a staffing model), the positions permuted: totally
/// unimodular, so every update in place cancels.
private func r4Intervals(order m: Int, longest: Int, seed: UInt64) -> [[Double]] {
    var rng = SeededGenerator(seed: seed)
    var places = Array(0..<m)
    places.shuffle(using: &rng)
    var dense = [[Double]](repeating: [Double](repeating: 0, count: m), count: m)
    for i in 0..<m {
        let length = rng.integer(in: 2...longest)
        let start = rng.integer(in: 0...(m - length))
        for q in start..<(start + length) { dense[i][places[q]] = 1 }
    }
    return dense
}

/// B whose third position has entries of about 1e-9 beside entries of 1 to 3: with that
/// position multiplied by 1e9 its condition number (infinity norm) is 10. The update of (1, 2) on the
/// pivot (0, 0) is 5e-15.
private let r4SmallColumn: [[Double]] = [[1, 1, 1e-9], [1, 3, 1.000005e-9], [0, 1, 2e-9]]

@Suite struct ReviewLU04Step4FindingTests {
    /// The absolute drop tolerance loses accuracy without a word long before it makes a false
    /// "singular" (the author's F2): every pivot is taken, the count is m, and the factors
    /// are not B's. A position with entries of 1e-9 beside entries of 1 loses an entry of
    /// 5e-15, and the solution of B·x = (3, 5.000005, 3), which is (1, 1, 1e9), leaves a
    /// residual of 5e-6 (without the drop: below 1e-14). A well conditioned matrix times
    /// 1e-12 is given back with errors of 6e-4 to 2.4e-3 of its largest entry, where row
    /// LU-04.6 asks for 1e-10.
    @Test func theDropToleranceLosesAccuracyWithoutReportingIt() {
        var workspace = r4Built(dense: r4SmallColumn)
        let count = workspace.factorize(pivotThreshold: 0.1, dropTolerance: 1e-14, singularityTolerance: 1e-11)
        #expect(count == 3, "the count reports nothing")
        let rhs = [3.0, 5.000005, 3.0]
        let residual = r4Residual(r4SmallColumn, r4Solve(workspace, rhs), rhs)
        #expect(residual <= 1e-9, "a residual of \(residual) on a right-hand side of 3 to 5")
        var worst = 0.0
        for base in r4DominantFamily() {
            let b = r4Scaled(base, by: 1e-12)
            var small = r4Built(dense: b)
            let taken = small.factorize(pivotThreshold: 0.1, dropTolerance: 1e-14, singularityTolerance: 1e-11)
            #expect(taken == b.count, "the count reports nothing")
            worst = max(worst, r4LargestDifference(r4Recovered(small), b) / small.largest)
        }
        #expect(worst <= 1e-10, "the factors miss B by \(worst) of its largest entry")
    }
}

@Suite struct ReviewLU04Step4ConfirmationTests {
    /// Where the false "singular" of F2 starts. On c · [[2, 1], [1, 2]] the update is 1.5c:
    /// at c = 2⁻⁴⁷ (7.1e-15) it is 1.07e-14 and stays, at 2⁻⁴⁸ it is dropped and one pivot is
    /// left. On nine well conditioned matrices all pivots are taken down to 1e-14, and at
    /// 1e-16 most are reported short. With no tolerance, or with one relative to the largest entry,
    /// every one is factored to rounding at every scale.
    @Test func theFalseSingularStartsWhereTheEntriesReachTheDropTolerance() {
        for (factor, expected) in [(0x1p-47, 2), (0x1p-48, 1)] {
            var pair = r4Built(dense: r4Scaled([[2, 1], [1, 2]], by: factor))
            let count = pair.factorize(pivotThreshold: 0.1, dropTolerance: 1e-14, singularityTolerance: 1e-11)
            #expect(count == expected, "factor \(factor)")
        }
        var shortAt: [Double: Int] = [:]
        for base in r4DominantFamily() {
            for factor in [1, 1e-3, 1e-8, 1e-12, 1e-14, 1e-16] {
                let b = r4Scaled(base, by: factor)
                var absolute = r4Built(dense: b)
                let count = absolute.factorize(pivotThreshold: 0.1, dropTolerance: 1e-14, singularityTolerance: 1e-11)
                if count < b.count { shortAt[factor, default: 0] += 1 }
                for tolerance in [0, 1e-14 * absolute.largest] {
                    var other = r4Built(dense: b)
                    let all = other.factorize(pivotThreshold: 0.1, dropTolerance: tolerance, singularityTolerance: 1e-11)
                    #expect(all == b.count, "factor \(factor), tolerance \(tolerance)")
                    #expect(r4LargestDifference(r4Recovered(other), b) <= 1e-12 * other.largest, "factor \(factor), tolerance \(tolerance)")
                }
            }
        }
        #expect(shortAt.keys.sorted() == [1e-16], "\(shortAt)")
        #expect(shortAt[1e-16, default: 0] >= 5, "\(shortAt)")
    }

    /// A tolerance relative to the largest entry of B repairs F2 and not the small column: it
    /// would drop the same 5e-15 (the largest entry is 3). Without a drop the residual is
    /// rounding.
    @Test func aToleranceRelativeToTheLargestEntryStillDropsInASmallColumn() {
        let rhs = [3.0, 5.000005, 3.0]
        var residuals: [Double] = []
        for tolerance in [0, 3e-14] {
            var workspace = r4Built(dense: r4SmallColumn)
            let count = workspace.factorize(pivotThreshold: 0.1, dropTolerance: tolerance, singularityTolerance: 1e-11)
            #expect(count == 3)
            residuals.append(r4Residual(r4SmallColumn, r4Solve(workspace, rhs), rhs))
        }
        #expect(residuals[0] <= 1e-14 && residuals[1] >= 1e-6, "\(residuals)")
    }

    /// Where the small column stands today and how it can reach the type. The dense
    /// factorization, which drops nothing, solves it to rounding. The engine's scaling lifts
    /// it to entries of about 1 when the columns are continuous; integer columns keep the
    /// factor 1, so with three integer columns, or with `ScalingMode.none`, the matrix
    /// arrives with its entries of 1e-9.
    @Test func theSmallColumnIsSolvedByTheDenseLUAndIsNotLiftedByScalingWhenItIsInteger() throws {
        var matrix = DenseMatrix(rows: 3, cols: 3)
        for i in 0..<3 { for p in 0..<3 { matrix[i, p] = r4SmallColumn[i][p] } }
        let rhs = [3.0, 5.000005, 3.0]
        var x = rhs
        let dense = try DenseLU(matrix)
        #expect(dense.deficientPivots(relativeTolerance: 1e-11).positions.isEmpty)
        dense.solve(&x)
        #expect(r4Residual(r4SmallColumn, x, rhs) <= 1e-14)
        var entries: [(row: Int, col: Int, value: Double)] = []
        for i in 0..<3 { for p in 0..<3 where r4SmallColumn[i][p] != 0 { entries.append((i, p, r4SmallColumn[i][p])) } }
        func largestOfTheThird(integer: [Int32], mode: ScalingMode) -> Double {
            let lp = CompiledLP(
                a: SparseCSC.fromTriplets(rows: 3, cols: 3, entries), c: [0, 0, 0], xl: [0, 0, 0], xu: [1, 1, 1e10],
                rl: [0, 0, 0], ru: [9, 9, 9], integerColumns: integer)
            let scaled = Scaler.scale(lp, mode: mode).a
            return scaled.values[scaled.colStart[2]..<scaled.colStart[3]].map(\.magnitude).max() ?? 0
        }
        #expect(largestOfTheThird(integer: [], mode: .geometricEquilibration) >= 0.5)
        #expect(largestOfTheThird(integer: [0, 1, 2], mode: .geometricEquilibration) <= 1e-8)
        #expect(largestOfTheThird(integer: [], mode: .none) <= 1e-8)
    }

    /// E8 (c) as an account: B minus the rows the factors give back is the sum of the dropped
    /// values, place by place, and nothing else, over many steps, for drops of updates and of
    /// fill. Integers and pivots of ±1, so everything is exact; every ±1 that a step
    /// computes is dropped (tolerance 1.5).
    @Test func theFactorsMissBByTheSumOfTheDropsAndNothingElse() {
        var droppedUpdates = 0
        var droppedFill = 0
        var twice = 0
        for trial in 0..<30 {
            let m = 8 + trial
            let b = r4Signs(order: m, density: 0.15, seed: UInt64(7100 + trial))
            var workspace = r4Built(dense: b)
            var account = [[Double]](repeating: [Double](repeating: 0, count: m), count: m)
            for _ in 0..<6 {
                var pivot: (Int, Int)?
                search: for i in 0..<m where workspace.rows[i].count > 1 {
                    for entry in workspace.rows[i] where entry.value.magnitude == 1 && workspace.colCount[Int(entry.position)] > 1 {
                        pivot = (i, Int(entry.position))
                        break search
                    }
                }
                guard let (i, j) = pivot else { break }
                let before = workspace.denseMatrix()
                let took = workspace.eliminate(row: Int32(i), position: Int32(j), dropTolerance: 1.5)
                #expect(took)
                let after = workspace.denseMatrix()
                for k in 0..<m where k != i && before[k][j] != 0 {
                    for p in 0..<m where p != j {
                        let exact = before[k][p] - before[k][j] / before[i][j] * before[i][p]
                        if exact == after[k][p] { continue }
                        if before[k][p] == 0 { droppedFill += 1 } else { droppedUpdates += 1 }
                        if account[k][p] != 0 { twice += 1 }
                        account[k][p] += exact - after[k][p]
                    }
                }
            }
            let recovered = r4Recovered(workspace)
            let missed = (0..<m).map { i in (0..<m).map { p in b[i][p] - recovered[i][p] } }
            #expect(missed == account, "trial \(trial)")
        }
        #expect(droppedFill > 100 && droppedUpdates > 0 && twice > 0, "\(droppedFill) fills, \(droppedUpdates) updates, \(twice) twice")
    }

    /// Two entries that are dropped side by side and apart in one row: every other entry
    /// keeps its value and its place in the order, an entry after a removed one is still
    /// updated, and fill comes last. (Kills: the entries are kept in another order.)
    @Test func theEntriesAfterADroppedOneAreUpdatedAndKeepTheirOrder() {
        var workspace = r4Built([
            [(0, 1), (4, 1), (3, 1), (1, 1)],
            [(5, 9), (3, 1), (1, 7), (0, 1), (4, 1), (2, 8)],
            [(0, 1), (3, 1), (4, 1), (2, 5), (5, 6)],
            [(3, 1), (4, 2)], [(1, 1), (2, 2)], [(4, 3), (5, 2)],
        ])
        let took = workspace.eliminate(row: 0, position: 0)
        #expect(took)
        #expect(workspace.rows[1].map(\.position) == [5, 1, 2] && workspace.rows[1].map(\.value) == [9, 6, 8])
        #expect(workspace.rows[2].map(\.position) == [2, 5, 1] && workspace.rows[2].map(\.value) == [5, 6, -1])
        #expect(workspace.rowCount == [0, 3, 3, 2, 2, 2])
        #expect(workspace.colCount == [0, 3, 3, 1, 2, 3])
        #expect(workspace.positionQueue == [3])
    }

    /// An entry the step does not compute is not looked at: a value below the tolerance, and
    /// a stored zero, stay in a row of the eta where the pivot row holds no entry, with
    /// their counts. (Kills: the test for a drop is asked of every entry of the row.)
    @Test func aSmallEntryThatIsNotUpdatedStays() {
        var workspace = r4Built([[(0, 1), (1, 1)], [(0, 1), (1, 4), (2, 1e-20), (3, 0)], [(2, 1), (3, 2)], [(1, 1), (3, 1)]])
        let took = workspace.eliminate(row: 0, position: 0)
        #expect(took)
        #expect(workspace.rows[1].map(\.position) == [1, 2, 3] && workspace.rows[1].map(\.value) == [3, 1e-20, 0])
        #expect(workspace.rowCount == [0, 3, 2, 2] && workspace.colCount == [0, 2, 2, 3])
    }

    /// A NaN is never dropped and an infinity never is, whatever the tolerance, as an update
    /// and as fill, and both keep their counts; a NaN as the tolerance drops exact zeros
    /// only.
    @Test func aValueThatIsNotFiniteIsNotDropped() {
        for tolerance in [0, 1e-14, 1e300, .infinity, .nan] {
            #expect(!DropWorkspace.isDropped(.nan, dropTolerance: tolerance))
            #expect(!DropWorkspace.isDropped(.infinity, dropTolerance: tolerance))
            #expect(!DropWorkspace.isDropped(-.infinity, dropTolerance: tolerance))
            #expect(DropWorkspace.isDropped(0, dropTolerance: tolerance) && DropWorkspace.isDropped(-0.0, dropTolerance: tolerance))
        }
        #expect(!DropWorkspace.isDropped(1e-300, dropTolerance: .nan))
        var workspace = r4Built([[(0, 1), (1, 1), (2, .nan)], [(0, 1), (1, .nan), (3, 5)], [(2, 1), (3, 1)], [(1, 1), (3, 1)]])
        let took = workspace.eliminate(row: 0, position: 0)
        #expect(took)
        #expect(workspace.rows[1].map(\.position) == [1, 3, 2], "the update stays, the fill is appended")
        #expect(workspace.rows[1][0].value.isNaN && workspace.rows[1][2].value.isNaN)
        #expect(workspace.rowCount == [0, 3, 2, 2] && workspace.colCount == [0, 2, 2, 3])
    }

    /// The queues after drops, driven as `factorize` drives them on matrices that cancel all
    /// the time: whatever a step newly leaves with one entry is in its queue, every queue
    /// entry that has gone stale (two namings, a count that is 0 meanwhile) is passed over,
    /// no usable singleton is left active, and nothing is pivoted twice.
    @Test func noSingletonIsMissedAndNoneIsTakenTwiceAfterDrops() {
        var emptied = 0
        for trial in 0..<16 {
            let m = 12 + 3 * trial
            let b = trial % 2 == 0
                ? r4Signs(order: m, density: 0.2, seed: UInt64(8200 + trial)) : r4Intervals(order: m, longest: m / 2, seed: UInt64(trial))
            var workspace = r4Built(dense: b)
            workspace.seedSingletonQueues()
            var wrong: [String] = []
            while true {
                _ = workspace.runSingletons()
                let floor = NumericsConstants.sparseLUSingularityTolerance * workspace.largest
                for p in 0..<m where workspace.positionActive[p] {
                    if workspace.colCount[p] == 1 && workspace.columnMax(Int32(p)) >= floor { wrong.append("position \(p) is left") }
                    if workspace.colCount[p] == 0 { emptied += 1 }
                }
                for i in 0..<m where workspace.rowActive[i] && workspace.rowCount[i] == 1 {
                    if workspace.rows[i][0].value.magnitude >= floor { wrong.append("row \(i) is left") }
                }
                let rowsBefore = workspace.rowCount
                let positionsBefore = workspace.colCount
                guard let next = workspace.choosePivot(singularityTolerance: 1e-11) else { break }
                let took = workspace.eliminate(row: next.row, position: next.position, floor: floor)
                guard took else {
                    wrong.append("refused")
                    break
                }
                for k in 0..<m {
                    if workspace.positionActive[k] && workspace.colCount[k] == 1 && positionsBefore[k] != 1 && !workspace.positionQueue.contains(Int32(k)) {
                        wrong.append("position \(k) is not queued")
                    }
                    if workspace.rowActive[k] && workspace.rowCount[k] == 1 && rowsBefore[k] != 1 && !workspace.rowQueue.contains(Int32(k)) {
                        wrong.append("row \(k) is not queued")
                    }
                }
            }
            #expect(wrong == [], "trial \(trial)")
            #expect(Set(workspace.pivots.map(\.row)).count == workspace.pivots.count, "trial \(trial)")
            #expect(Set(workspace.pivots.map(\.position)).count == workspace.pivots.count, "trial \(trial)")
            #expect(r4LargestDifference(r4Recovered(workspace), b) <= 1e-11, "trial \(trial)")
        }
        #expect(emptied > 0, "no drop of the family leaves a position with no entry")
    }

    /// What the lazy lists cost where every update in place cancels (rows of consecutive
    /// ones) and on sign matrices: the names in the lists of the active positions stay below
    /// twice their entries, summed over the steps (1.2 to 1.6 measured), and one row is
    /// named at most a few times.
    @Test func theListsStayShortWhereEntriesDropAndComeBack() {
        for seed in 0..<3 {
            for (label, b) in [
                ("consecutive ones", r4Intervals(order: 160, longest: 80, seed: UInt64(seed))),
                ("signs", r4Signs(order: 60, density: 0.1, seed: UInt64(seed))),
            ] {
                var workspace = r4Built(dense: b)
                workspace.seedSingletonQueues()
                var names = 0
                var entries = 0
                while true {
                    _ = workspace.runSingletons()
                    guard let next = workspace.choosePivot(singularityTolerance: 1e-11) else { break }
                    let took = workspace.eliminate(row: next.row, position: next.position)
                    guard took else { break }
                    for p in 0..<workspace.m where workspace.positionActive[p] {
                        names += workspace.positionRows[p].count
                        entries += workspace.colCount[p]
                    }
                }
                #expect(entries > 0 && names <= 2 * entries, "\(label), seed \(seed): \(names) names for \(entries) entries")
            }
        }
    }

    /// The other end of an absolute tolerance: where the entries are about 1e6, the rounding
    /// noise of an update that cancels in exact arithmetic is above 1e-14 and stays as an
    /// entry (at entries of about 1 all of it goes). It is never a pivot: it is below the
    /// relative floor, and the singular matrix is reported short at both scales.
    @Test func roundingNoiseOfLargeEntriesStaysAndIsNeverAPivot() {
        var kept: [Double: Int] = [:]
        for factor in [1, 0x1p20] {
            var rng = SeededGenerator(seed: 77)
            for trial in 0..<40 {
                // Row 1 is a multiple of row 0, up to its rounding.
                let row = (0..<3).map { _ in rng.uniform(in: 1...2) }
                let ratio = rng.uniform(in: 0.5...1)
                let last = (0..<3).map { _ in rng.uniform(in: 1...2) }
                var workspace = r4Built(dense: r4Scaled([row, row.map { $0 * ratio }, last], by: factor))
                let took = workspace.eliminate(row: 0, position: 0)
                #expect(took)
                kept[factor, default: 0] += workspace.rowCount[1]
                let count = workspace.factorize(pivotThreshold: 0.1, dropTolerance: 1e-14, singularityTolerance: 1e-11)
                #expect(count == 2, "factor \(factor), trial \(trial)")
            }
        }
        #expect(kept[1] == 0 && kept[0x1p20, default: 0] > 0, "\(kept)")
    }
}
