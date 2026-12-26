import Foundation
import Testing
import ZTronLPCore
import ZTronLPSimplex
import ZTronLPTestSupport

@Suite struct FixtureTests {
    /// Day-1 gate: every netlib fixture parses, with the dimensions of the specification's table.
    @Test(arguments: ReferenceValues.netlib)
    func netlibFixtureParses(_ instance: ReferenceInstance) throws {
        let lp = try NetlibFixtures.load(instance.name)
        #expect(lp.m == instance.rows)
        #expect(lp.n == instance.columns)
        #expect(lp.integerColumns.isEmpty)
        #expect(lp.sense == .minimize)
        // Round trip through the writer.
        let again = try MPSFormat.read(MPSFormat.write(lp))
        #expect(again == lp)
    }

    /// §14.1: the reference optima must match the netlib README bundled with the fixtures.
    @Test func referenceValuesMatchTheNetlibReadme() throws {
        let readme = try #require(NetlibFixtures.readme())
        for instance in ReferenceValues.netlib {
            let key = instance.name.uppercased()
            // Every number the README prints on a line that starts with the instance's name.
            var published: [Double] = []
            for line in readme.split(separator: "\n") {
                let tokens = line.split(separator: " ")
                guard tokens.first.map(String.init) == key else { continue }
                for token in tokens.dropFirst() where token.contains("E+") || token.contains("E-") {
                    if let value = Double(token) { published.append(value) }
                }
            }
            #expect(!published.isEmpty, "\(key) is not in the README")
            let best = published.map { ReferenceValues.relativeError($0, reference: instance.optimalObjective) }.min() ?? 1
            #expect(best < 1e-10, "\(key): \(instance.optimalObjective) is not a value the README publishes")
        }
    }

    @Test func constructedInstancesAreFeasibleAndComplementary() {
        for instance in InstanceGenerator.constructedSuite(count: 40, seed: 11) {
            let lp = instance.lp
            let violation = lp.maxViolation(at: instance.primal)
            #expect(violation.bounds <= 1e-9 && violation.rows <= 1e-9)
            // Dual feasibility of the constructed pair, in the minimization form.
            let d = lp.reducedCosts(forDuals: instance.dual)
            var dualObjective = 0.0
            for j in 0..<lp.n {
                let x = instance.primal[j]
                if x > lp.xl[j] + 1e-9 { #expect(d[j] <= 1e-9) }
                if x < lp.xu[j] - 1e-9 { #expect(d[j] >= -1e-9) }
                let bound = d[j] > 0 ? lp.xl[j] : lp.xu[j]
                if d[j] != 0 && bound.isFinite { dualObjective += d[j] * bound }
            }
            // The row half of the certificate: the logical entries are the row duals, and the
            // same rule holds for them against the row's activity.
            let activity = lp.rowActivity(instance.primal)
            for i in 0..<lp.m {
                let y = d[lp.n + i]
                if activity[i] > lp.rl[i] + 1e-9 {
                    #expect(y <= 1e-9, "seed \(instance.seed), row \(i): dual \(y) on a row above its lower bound")
                }
                if activity[i] < lp.ru[i] - 1e-9 {
                    #expect(y >= -1e-9, "seed \(instance.seed), row \(i): dual \(y) on a row below its upper bound")
                }
                let bound = y > 0 ? lp.rl[i] : lp.ru[i]
                if y != 0 && bound.isFinite { dualObjective += y * bound }
            }
            // Strong duality in the minimization form: no gap between cᵀx and the dual objective.
            let primalObjective = lp.internalObjective(at: instance.primal)
            #expect(
                abs(primalObjective - dualObjective) <= 1e-9 * max(1, abs(primalObjective)),
                "seed \(instance.seed): primal \(primalObjective), dual \(dualObjective)")
            #expect(abs(lp.objective(at: instance.primal) - instance.objective) <= 1e-9 * max(1, abs(instance.objective)))
        }
    }

    // MARK: - Planted rows (specification v0.2, PRE-03)

    /// What the known point may violate after planting: rounding in the planted rows' activities.
    private static let plantedPointTolerance = 1e-9

    /// The base of planting `seed`: a constructed optimum whose shape and options vary with it.
    private static func plantingBase(_ seed: UInt64) -> ConstructedInstance {
        var options = ConstructedOptions()
        options.degenerate = seed % 5 == 1
        options.freeColumns = seed % 5 == 2
        options.rangeRows = seed % 5 == 3
        options.maximize = seed % 5 == 4
        return InstanceGenerator.constructedOptimum(
            rows: 8 + Int(seed % 9), columns: 20 + Int(seed % 13), seed: 7_000 + seed, options: options)
    }

    /// The stored entries of row `i`, in ascending column order.
    private static func rowEntries(_ lp: CompiledLP, _ i: Int) -> [(col: Int, value: Double)] {
        lp.aT.range(ofColumn: i).map { (col: Int(lp.aT.rowIndex[$0]), value: lp.aT.values[$0]) }
    }

    /// How far the activity bound of a row may be from the bound the generator set from it:
    /// `RowActivity` sums in double-double, the generator in plain doubles. Relative to the bound.
    private static let activityBoundTolerance = 1e-12

    /// The least distance, in units of the source row, between a loosened end of a planted
    /// duplicate and the end of the row's activity range: closer, the end would be redundant
    /// on its own and rule P2 would take it before P7 sees the pair.
    private static let loosenedEndMargin = 0.25

    /// PRE-03.1: a planted duplicate is a multiple of a row of the base and keeps the known point.
    @Test func plantedDuplicateRowsKeepTheKnownPoint() {
        var loosened = 0
        var kept = 0
        for seed in UInt64(0)..<100 {
            let base = Self.plantingBase(seed)
            let planted = InstanceGenerator.planted(base, rows: 6, seed: seed, kinds: [.duplicate])
            let lp = planted.lp
            let violation = lp.maxViolation(at: planted.primal)
            #expect(
                violation.bounds <= Self.plantedPointTolerance && violation.rows <= Self.plantedPointTolerance,
                "seed \(seed): violation \(violation)")
            #expect(planted.plantedRows.map(\.index) == Array(base.lp.m..<(base.lp.m + 6)))
            #expect(lp.m == base.lp.m + 6 && planted.dual.count == lp.m)
            let activity = RowActivity(lp: lp, lower: lp.xl, upper: lp.xu)
            for row in planted.plantedRows {
                #expect(row.kind == .duplicate, "seed \(seed), row \(row.index)")
                guard let source = row.source, let factor = row.factor else {
                    Issue.record("seed \(seed), row \(row.index): a duplicate without its source or factor")
                    continue
                }
                #expect([2, 0.5, 3, -7].contains(factor) && source < base.lp.m)
                // The row is the factor times its source, entry by entry.
                let copy = Self.rowEntries(lp, row.index)
                let original = Self.rowEntries(lp, source)
                #expect(copy.map(\.col) == original.map(\.col))
                #expect(copy.map(\.value) == original.map { factor * $0.value })
                #expect(!copy.isEmpty)
                // Rule P7's own comparison: the row says `rl/λ ≤ aᵀx ≤ ru/λ` of its source (ends
                // swapped for λ < 0), and that is never tighter than the source, to the last bit.
                let k = row.index
                let impliedLower = factor > 0 ? lp.rl[k] / factor : lp.ru[k] / factor
                let impliedUpper = factor > 0 ? lp.ru[k] / factor : lp.rl[k] / factor
                #expect(
                    impliedLower <= lp.rl[source] && impliedUpper >= lp.ru[source],
                    "seed \(seed), row \(k), λ = \(factor): [\(impliedLower), \(impliedUpper)] against [\(lp.rl[source]), \(lp.ru[source])]")
                // A loosened end stays inside the row's activity range by a margin: it is not
                // redundant on its own.
                let margin = Self.loosenedEndMargin * abs(factor) * (1 - Self.activityBoundTolerance)
                let lowerIsLoosened = factor > 0 ? impliedLower < lp.rl[source] - Self.loosenedEndMargin : impliedUpper > lp.ru[source] + Self.loosenedEndMargin
                let upperIsLoosened = factor > 0 ? impliedUpper > lp.ru[source] + Self.loosenedEndMargin : impliedLower < lp.rl[source] - Self.loosenedEndMargin
                if lowerIsLoosened {
                    loosened += 1
                    #expect(lp.rl[k] - activity.minActivity(k) >= margin, "seed \(seed), row \(k): lower end \(lp.rl[k]), minimum activity \(activity.minActivity(k))")
                } else if lp.rl[k].isFinite {
                    kept += 1
                }
                if upperIsLoosened {
                    loosened += 1
                    #expect(activity.maxActivity(k) - lp.ru[k] >= margin, "seed \(seed), row \(k): upper end \(lp.ru[k]), maximum activity \(activity.maxActivity(k))")
                } else if lp.ru[k].isFinite {
                    kept += 1
                }
            }
        }
        // Both ways of setting an end occur.
        #expect(loosened > 50 && kept > 50, "\(loosened) loosened ends, \(kept) kept ones")
    }

    /// The minimum and maximum activity of row `i` over the column bounds, summed in ascending
    /// column order: the L and U of specification v0.2 §7.2.
    private static func activityRange(_ lp: CompiledLP, _ i: Int) -> (minimum: Double, maximum: Double) {
        var minimum = 0.0
        var maximum = 0.0
        for entry in rowEntries(lp, i) {
            minimum += entry.value * (entry.value > 0 ? lp.xl[entry.col] : lp.xu[entry.col])
            maximum += entry.value * (entry.value > 0 ? lp.xu[entry.col] : lp.xl[entry.col])
        }
        return (minimum, maximum)
    }

    /// PRE-03.2: a planted redundant row can never bind, and keeps the known point.
    @Test func plantedRedundantRowsKeepTheKnownPoint() {
        var tight = 0
        for seed in UInt64(0)..<100 {
            let base = Self.plantingBase(seed)
            let planted = InstanceGenerator.planted(base, rows: 6, seed: seed, kinds: [.redundant])
            let lp = planted.lp
            let violation = lp.maxViolation(at: planted.primal)
            #expect(
                violation.bounds <= Self.plantedPointTolerance && violation.rows <= Self.plantedPointTolerance,
                "seed \(seed): violation \(violation)")
            #expect(planted.plantedRows.count == 6)
            let activity = RowActivity(lp: lp, lower: lp.xl, upper: lp.xu)
            for row in planted.plantedRows {
                #expect(row.kind == .redundant && row.source == nil && row.factor == nil)
                let entries = Self.rowEntries(lp, row.index)
                #expect(!entries.isEmpty)
                #expect(entries.allSatisfy { lp.xl[$0.col].isFinite && lp.xu[$0.col].isFinite })
                // The bounds enclose the activity range, exactly: no tolerance is needed.
                let range = Self.activityRange(lp, row.index)
                #expect(
                    lp.rl[row.index].isFinite && lp.ru[row.index].isFinite
                        && lp.rl[row.index] <= range.minimum && lp.ru[row.index] >= range.maximum,
                    "seed \(seed), row \(row.index): [\(lp.rl[row.index]), \(lp.ru[row.index])] against \(range)")
                if lp.rl[row.index] == range.minimum && lp.ru[row.index] == range.maximum { tight += 1 }
                // The same against the activity bounds presolve reads.
                let lower = lp.rl[row.index]
                let upper = lp.ru[row.index]
                #expect(
                    lower <= activity.minActivity(row.index) + Self.activityBoundTolerance * max(1, abs(lower))
                        && upper >= activity.maxActivity(row.index) - Self.activityBoundTolerance * max(1, abs(upper)),
                    "seed \(seed), row \(row.index): [\(lower), \(upper)] against RowActivity")
            }
        }
        // δ = 0 for about one row in four of the 600.
        #expect(tight > 100 && tight < 200, "\(tight) rows with δ = 0")
    }

    /// How far a forcing row's bound may be from its activity bound (PRE-03.3).
    private static let forcingSideTolerance = 1e-12

    /// PRE-03.3: a planted forcing row's finite bound is its extreme activity, attained by the known point.
    @Test func plantedForcingRowsKeepTheKnownPoint() {
        var atUpper = 0
        var atLower = 0
        for seed in UInt64(0)..<100 {
            let base = Self.plantingBase(seed)
            // A forcing row takes up to four columns of its own: ask for what the base can carry.
            let resting = (0..<base.lp.n).filter {
                base.lp.xl[$0] < base.lp.xu[$0] && (base.primal[$0] == base.lp.xl[$0] || base.primal[$0] == base.lp.xu[$0])
            }.count
            let count = min(6, resting / 4)
            #expect(count >= 1, "seed \(seed): \(resting) columns on a bound")
            let planted = InstanceGenerator.planted(base, rows: count, seed: seed, kinds: [.forcing])
            let lp = planted.lp
            let violation = lp.maxViolation(at: planted.primal)
            #expect(
                violation.bounds <= Self.plantedPointTolerance && violation.rows <= Self.plantedPointTolerance,
                "seed \(seed): violation \(violation)")
            #expect(planted.plantedRows.count == count)
            let activity = RowActivity(lp: lp, lower: lp.xl, upper: lp.xu)
            var forced: Set<Int> = []
            for row in planted.plantedRows {
                #expect(row.kind == .forcing && row.source == nil && row.factor == nil)
                let entries = Self.rowEntries(lp, row.index)
                #expect(entries.count >= 2 && entries.count <= 4)
                // No column is in two forcing rows: each row still has its columns when its turn comes.
                #expect(forced.isDisjoint(with: entries.map(\.col)), "seed \(seed), row \(row.index) shares a column")
                forced.formUnion(entries.map(\.col))
                // The forcing side against the activity bound presolve reads.
                let side = lp.rl[row.index] == -.infinity ? lp.ru[row.index] : lp.rl[row.index]
                let bound = lp.rl[row.index] == -.infinity ? activity.minActivity(row.index) : activity.maxActivity(row.index)
                #expect(abs(side - bound) <= Self.activityBoundTolerance * max(1, abs(side)), "seed \(seed), row \(row.index): \(side) against \(bound)")
                let range = Self.activityRange(lp, row.index)
                let forcesAtUpper = lp.rl[row.index] == -.infinity
                if forcesAtUpper {
                    atUpper += 1
                    #expect(abs(lp.ru[row.index] - range.minimum) <= Self.forcingSideTolerance, "seed \(seed), row \(row.index)")
                    #expect(range.maximum > range.minimum)
                } else {
                    atLower += 1
                    #expect(lp.ru[row.index] == .infinity)
                    #expect(abs(lp.rl[row.index] - range.maximum) <= Self.forcingSideTolerance, "seed \(seed), row \(row.index)")
                    #expect(range.minimum < range.maximum)
                }
                // The known point has every column of the row on the bound the row forces.
                for entry in entries {
                    let towardLower = (entry.value > 0) == forcesAtUpper
                    let forced = towardLower ? lp.xl[entry.col] : lp.xu[entry.col]
                    #expect(planted.primal[entry.col] == forced, "seed \(seed), row \(row.index), column \(entry.col)")
                    #expect(lp.xl[entry.col] < lp.xu[entry.col])
                }
            }
        }
        // One row in two forces at its lower bound.
        #expect(atUpper > 75 && atLower > 75, "\(atUpper) at upper, \(atLower) at lower")
    }

    /// PRE-03.4: the seed mixes the three kinds and orders them; every planted row is listed with its kind.
    @Test func plantedRowsAreListedByKind() {
        var firstKinds: Set<PlantedRowKind> = []
        var occurrences: [PlantedRowKind: Int] = [:]
        for seed in UInt64(0)..<100 {
            let base = Self.plantingBase(seed)
            let rows = 3 + Int(seed % 6)
            let planted = InstanceGenerator.planted(base, rows: rows, seed: seed)
            let lp = planted.lp
            #expect(planted.plantedRows.count == rows)
            #expect(planted.plantedRows.map(\.index) == Array(base.lp.m..<(base.lp.m + rows)))
            #expect(lp.m == base.lp.m + rows && lp.n == base.lp.n && planted.dual.count == lp.m)
            // The base is untouched: its rows, its point and its objective.
            #expect((0..<base.lp.m).allSatisfy { lp.rl[$0] == base.lp.rl[$0] && lp.ru[$0] == base.lp.ru[$0] })
            #expect(planted.primal == base.primal && planted.objective == base.objective)
            let violation = lp.maxViolation(at: planted.primal)
            #expect(
                violation.bounds <= Self.plantedPointTolerance && violation.rows <= Self.plantedPointTolerance,
                "seed \(seed): violation \(violation)")
            // Each listed kind is the row's structure.
            for row in planted.plantedRows {
                occurrences[row.kind, default: 0] += 1
                let range = Self.activityRange(lp, row.index)
                switch row.kind {
                case .duplicate:
                    #expect(row.source != nil && row.factor != nil)
                case .redundant:
                    #expect(row.source == nil && lp.rl[row.index] <= range.minimum && lp.ru[row.index] >= range.maximum)
                case .forcing:
                    #expect(row.source == nil && (lp.ru[row.index] == range.minimum || lp.rl[row.index] == range.maximum))
                }
            }
            // No column is in two forcing rows.
            let forcingColumns = planted.plantedRows.filter { $0.kind == .forcing }.flatMap { Self.rowEntries(lp, $0.index).map(\.col) }
            #expect(Set(forcingColumns).count == forcingColumns.count, "seed \(seed): forcing rows share a column")
            // These bases carry all three kinds, so each instance has all three.
            #expect(Set(planted.plantedRows.map(\.kind)).count == PlantedRowKind.allCases.count, "seed \(seed)")
            // No rows asked for: the base comes back, whatever the kinds.
            let none = InstanceGenerator.planted(base, rows: 0, seed: seed, kinds: [])
            #expect(none.lp == base.lp && none.primal == base.primal && none.dual == base.dual && none.plantedRows.isEmpty)
            if let first = planted.plantedRows.first { firstKinds.insert(first.kind) }
            // The same seed plants the same rows.
            let again = InstanceGenerator.planted(base, rows: rows, seed: seed)
            #expect(again.lp == lp && again.plantedRows == planted.plantedRows)
        }
        for kind in PlantedRowKind.allCases {
            #expect(occurrences[kind, default: 0] >= 100, "\(kind): \(occurrences[kind, default: 0]) rows")
        }
        // The order is seeded: the first planted row is not always of the same kind.
        #expect(firstKinds.count == PlantedRowKind.allCases.count)
        // The seed chooses the kinds when there are fewer rows than kinds.
        var single: Set<PlantedRowKind> = []
        var pairs: Set<PlantedRowKind> = []
        for seed in UInt64(0)..<100 {
            let base = Self.plantingBase(seed)
            single.formUnion(InstanceGenerator.planted(base, rows: 1, seed: seed).plantedRows.map(\.kind))
            let two = InstanceGenerator.planted(base, rows: 2, seed: seed).plantedRows.map(\.kind)
            #expect(Set(two).count == 2, "seed \(seed): two rows of one kind")
            pairs.formUnion(two)
        }
        #expect(single.count == PlantedRowKind.allCases.count, "one row: only \(single)")
        // A base that carries one kind only (no column has two finite bounds or sits on a
        // bound) gets that kind; forcing rows that use their columns up give way to the others.
        let hilbert = InstanceGenerator.hilbert(order: 5, form: .covering)
        #expect(InstanceGenerator.planted(hilbert, rows: 4, seed: 1).plantedRows.allSatisfy { $0.kind == .duplicate })
        let crowded = InstanceGenerator.planted(Self.plantingBase(0), rows: 40, seed: 1)
        #expect(crowded.plantedRows.count == 40 && Set(crowded.plantedRows.map(\.kind)).count == 3)
        let crowdedColumns = crowded.plantedRows.filter { $0.kind == .forcing }.flatMap { Self.rowEntries(crowded.lp, $0.index).map(\.col) }
        #expect(Set(crowdedColumns).count == crowdedColumns.count)
        #expect(pairs.count == PlantedRowKind.allCases.count, "two rows: only \(pairs)")
    }

    /// PRE-03.5: planting never moves the optimum: the planted problem solved without presolve has
    /// the objective of the instance it was built from.
    @Test func plantedRowsDoNotMoveTheOptimum() async throws {
        var occurrences: [PlantedRowKind: Int] = [:]
        var maximizations = 0
        for seed in UInt64(0)..<100 {
            let base = Self.plantingBase(seed)
            let planted = InstanceGenerator.planted(base, rows: 3 + Int(seed % 6), seed: seed)
            let lp = planted.lp
            for row in planted.plantedRows { occurrences[row.kind, default: 0] += 1 }
            if lp.sense == .maximize { maximizations += 1 }
            let analysis = try await Simplex(presolve: false).solve(lp)
            #expect(analysis.status == .optimal, "seed \(seed): \(analysis.status)")
            let objective = try #require(analysis.objectiveValue, "seed \(seed): no objective")
            // Both the solve and the instance report in the model's own sense: the solve's
            // objective is also the model's objective at the point the solve returns.
            let returned = try #require(analysis.primal, "seed \(seed): no primal")
            #expect(
                abs(lp.objective(at: returned) - objective) <= 1e-9 * max(1, abs(objective)),
                "seed \(seed): reported \(objective), model objective at the returned point \(lp.objective(at: returned))")
            #expect(
                abs(objective - planted.objective) <= 1e-9 * max(1, abs(planted.objective)),
                "seed \(seed) (\(lp.sense)): returned \(objective), known \(planted.objective), planted \(planted.plantedRows)")
        }
        // The test cannot pass on instances without planted rows, or without a maximization.
        for kind in PlantedRowKind.allCases {
            #expect(occurrences[kind, default: 0] >= 1, "\(kind): \(occurrences[kind, default: 0]) rows")
        }
        #expect(maximizations > 0)
    }

    // MARK: - Planted columns (specification v0.2, PRE-04)

    /// The pair `(primal, dual)` of a planted instance is optimal: the point is feasible, and
    /// every reduced cost and every row dual has the sign its column's or row's position allows.
    private static func expectAnOptimalPair(_ planted: PlantedInstance, _ label: String) {
        if let defect = optimalPairDefect(planted) { Issue.record("\(label): \(defect)") }
    }

    /// What keeps `(primal, dual)` from being an optimal pair of the planted problem, or `nil`.
    private static func optimalPairDefect(_ planted: PlantedInstance) -> String? {
        let lp = planted.lp
        let tolerance = plantedPointTolerance
        guard planted.primal.count == lp.n && planted.dual.count == lp.m else { return "the point or the duals have the wrong size" }
        let violation = lp.maxViolation(at: planted.primal)
        guard violation.bounds <= tolerance && violation.rows <= tolerance else { return "violation \(violation)" }
        let d = lp.reducedCosts(forDuals: planted.dual)
        let activity = lp.rowActivity(planted.primal)
        for j in 0..<lp.n {
            if planted.primal[j] > lp.xl[j] + tolerance && d[j] > tolerance { return "column \(j): d = \(d[j]) above its lower bound" }
            if planted.primal[j] < lp.xu[j] - tolerance && d[j] < -tolerance { return "column \(j): d = \(d[j]) below its upper bound" }
        }
        for i in 0..<lp.m {
            let y = planted.dual[i]
            if activity[i] > lp.rl[i] + tolerance && y > tolerance { return "row \(i): y = \(y) above its lower bound" }
            if activity[i] < lp.ru[i] - tolerance && y < -tolerance { return "row \(i): y = \(y) below its upper bound" }
        }
        return nil
    }

    /// The stored entries of column `j`, in ascending row order.
    private static func columnEntries(_ lp: CompiledLP, _ j: Int) -> [(row: Int, value: Double)] {
        lp.a.range(ofColumn: j).map { (row: Int(lp.a.rowIndex[$0]), value: lp.a.values[$0]) }
    }

    /// PRE-04.1: a planted slack turns its row into an equality and keeps the known point and the objective.
    @Test func plantedSlacksKeepTheKnownPoint() {
        var halfBounded = 0
        var ranged = 0
        var atABound = 0
        for seed in UInt64(0)..<100 {
            let base = Self.plantingBase(seed)
            let inequalities = (0..<base.lp.m).filter { base.lp.rl[$0] < base.lp.ru[$0] }.count
            let count = min(4, inequalities)
            let planted = InstanceGenerator.planted(base, columns: count, seed: seed, kinds: [.slack])
            let lp = planted.lp
            Self.expectAnOptimalPair(planted, "seed \(seed)")
            // The objective is unchanged: as a function of the old columns, and at the extended point.
            #expect(Array(lp.c[..<base.lp.n]) == base.lp.c && lp.c0 == base.lp.c0 && lp.sense == base.lp.sense)
            #expect(lp.objective(at: planted.primal) == base.lp.objective(at: base.primal), "seed \(seed)")
            #expect(planted.objective == base.objective && Array(planted.primal[..<base.lp.n]) == base.primal)
            #expect(lp.m == base.lp.m && planted.dual == base.dual && planted.plantedRows.isEmpty)
            #expect(planted.plantedColumns.map(\.index) == Array(base.lp.n..<(base.lp.n + count)))
            #expect(Set(planted.plantedColumns.compactMap(\.row)).count == count, "seed \(seed): a row with two slacks")
            let activity = base.lp.rowActivity(base.primal)
            for column in planted.plantedColumns {
                #expect(column.kind == .slack && column.source == nil && column.factor == nil)
                guard let row = column.row else {
                    Issue.record("seed \(seed), column \(column.index): a slack without its row")
                    continue
                }
                let s = column.index
                // aᵀx − s = 0, s cost-free in the row's old bounds, at the row's activity.
                #expect(lp.rl[row] == 0 && lp.ru[row] == 0 && lp.c[s] == 0)
                let entries = Self.columnEntries(lp, s)
                #expect(entries.count == 1 && entries.first?.row == row && entries.first?.value == -1)
                #expect(lp.xl[s] == base.lp.rl[row] && lp.xu[s] == base.lp.ru[row] && lp.xl[s] < lp.xu[s])
                #expect(planted.primal[s] == activity[row])
                if lp.xl[s].isFinite != lp.xu[s].isFinite { halfBounded += 1 }
                if lp.xl[s].isFinite && lp.xu[s].isFinite { ranged += 1 }
                if planted.primal[s] == lp.xl[s] || planted.primal[s] == lp.xu[s] { atABound += 1 }
            }
        }
        // Rows with an infinite bound, rows with two finite ones, slacks on a bound: all occur.
        #expect(halfBounded > 100 && ranged > 0 && atABound > 100, "\(halfBounded) half-bounded, \(ranged) ranged, \(atABound) at a bound")
    }

    /// The range row `row` leaves column `t`, its one column with a single entry, over the
    /// bounds of the row's other columns: with a the entry of t, b the row's bound and
    /// [L, U] the range of the other columns' part (each at the bound its sign asks for),
    /// a > 0 gives [(b − U)/a, (b − L)/a] and a < 0 gives [(b − L)/a, (b − U)/a]. An end is
    /// infinite where a bound that enters it is. Plain double sums, recomputed here from the
    /// instance.
    private static func impliedRange(_ lp: CompiledLP, row: Int, column t: Int) -> (lower: Double, upper: Double) {
        var least = 0.0
        var most = 0.0
        var a = 1.0
        for entry in rowEntries(lp, row) {
            if entry.col == t { a = entry.value; continue }
            least += entry.value * (entry.value > 0 ? lp.xl[entry.col] : lp.xu[entry.col])
            most += entry.value * (entry.value > 0 ? lp.xu[entry.col] : lp.xl[entry.col])
        }
        let fromLeast = (lp.rl[row] - least) / a
        let fromMost = (lp.rl[row] - most) / a
        return a > 0 ? (fromMost, fromLeast) : (fromLeast, fromMost)
    }

    /// What PRE-12.2 promises of one planted column of its two kinds; the tallies count ends.
    private static func checkImpliedColumn(
        _ planted: PlantedInstance, _ column: PlantedColumn, _ label: String,
        finiteEnds: inout Int, openEnds: inout Int, zeroMargins: inout Int, smallestCut: inout Double
    ) {
        let lp = planted.lp
        let tolerance = plantedPointTolerance
        guard let row = column.row else { Issue.record("\(label): no row"); return }
        let t = column.index
        // One entry, in an equality row; a cost; the row's dual leaves t the reduced cost 0.
        let entries = columnEntries(lp, t)
        #expect(entries.count == 1 && entries.first?.row == row && entries.first?.value != 0, "\(label)")
        #expect(lp.rl[row] == lp.ru[row] && lp.rl[row].isFinite && lp.c[t] != 0, "\(label)")
        if let a = entries.first?.value { #expect(abs(lp.c[t] - a * planted.dual[row]) <= tolerance, "\(label)") }
        let range = impliedRange(lp, row: row, column: t)
        let value = planted.primal[t]
        #expect(lp.xl[t] <= value + tolerance && value <= lp.xu[t] + tolerance, "\(label): \(value) outside [\(lp.xl[t]), \(lp.xu[t])]")
        switch column.kind {
        case .impliedFreeSingleton:
            // Each end: no bound where the row gives none; else a bound at or beyond the
            // implied end (to the rounding of the two computations).
            for (bound, implied, outward) in [(lp.xl[t], range.lower, -1.0), (lp.xu[t], range.upper, 1.0)] {
                if implied.isInfinite {
                    #expect(bound == implied, "\(label): a bound \(bound) at an end the row does not bound")
                    openEnds += 1
                } else {
                    let margin = (bound - implied) * outward
                    #expect(bound.isFinite && margin >= -tolerance, "\(label): bound \(bound) inside the implied end \(implied)")
                    finiteEnds += 1
                    if abs(margin) <= 1e-12 { zeroMargins += 1 }
                }
            }
        case .boundedSingleton:
            // One bound cuts into the implied range, by 3e-3 at least: the generator's
            // smallest cut is 0.25 × 0.5 × 0.1 / 4 = 0.003125 (a quarter of the room; an entry
            // of 0.5 at least on a column 0.1 at least from its bound; over an entry of 4 at
            // most). The known value keeps as much on its side.
            // An end the row does not bound cannot be cut: it counts as −∞ here, and the
            // column has no bound there.
            let cutBelow = range.lower.isFinite ? lp.xl[t] - range.lower : -Double.infinity
            let cutAbove = range.upper.isFinite ? range.upper - lp.xu[t] : -Double.infinity
            if !range.lower.isFinite { #expect(lp.xl[t] == range.lower, "\(label)") }
            if !range.upper.isFinite { #expect(lp.xu[t] == range.upper, "\(label)") }
            let cut = max(cutBelow, cutAbove)
            #expect(cut >= 3e-3 && cut.isFinite, "\(label): cuts \(cutBelow) and \(cutAbove)")
            #expect(min(cutBelow, cutAbove) <= tolerance, "\(label): both ends cut")
            let inside = cutAbove >= cutBelow ? lp.xu[t] - value : value - lp.xl[t]
            #expect(inside >= 3e-3, "\(label): the known value is \(inside) from the bound that cuts")
            smallestCut = min(smallestCut, cut)
        default:
            Issue.record("\(label): kind \(column.kind)")
        }
    }

    /// PRE-12.2: planted implied free singletons and bounded singletons keep the known point,
    /// which stays an optimal pair with the same objective; 100 seeds, violation ≤ 1e-9.
    @Test func plantedImpliedFreeSingletonsKeepTheKnownPoint() {
        var counts: [PlantedColumnKind: Int] = [:]
        var finiteEnds = 0
        var openEnds = 0
        var zeroMargins = 0
        var smallestCut = Double.infinity
        for seed in UInt64(0)..<100 {
            let base = Self.plantingBase(seed)
            let planted = InstanceGenerator.planted(
                base, columns: 4, seed: seed, kinds: [.impliedFreeSingleton, .boundedSingleton])
            let lp = planted.lp
            Self.expectAnOptimalPair(planted, "seed \(seed)")
            #expect(planted.objective == base.objective && Array(planted.primal[..<base.lp.n]) == base.primal)
            #expect(
                abs(lp.objective(at: planted.primal) - planted.objective) <= Self.plantedPointTolerance,
                "seed \(seed): \(lp.objective(at: planted.primal)) against the known \(planted.objective)")
            #expect(lp.m == base.lp.m + 4 && Array(planted.dual[..<base.lp.m]) == base.dual)
            #expect(planted.plantedColumns.map(\.index) == Array(base.lp.n..<(base.lp.n + 4)))
            #expect(planted.plantedColumns.compactMap(\.row) == Array(base.lp.m..<(base.lp.m + 4)))
            // The bounds of the base's columns are the base's.
            #expect(Array(lp.xl[..<base.lp.n]) == base.lp.xl && Array(lp.xu[..<base.lp.n]) == base.lp.xu)
            for column in planted.plantedColumns {
                counts[column.kind, default: 0] += 1
                #expect(column.source == nil && column.factor == nil)
                Self.checkImpliedColumn(
                    planted, column, "seed \(seed), column \(column.index)", finiteEnds: &finiteEnds,
                    openEnds: &openEnds, zeroMargins: &zeroMargins, smallestCut: &smallestCut)
            }
        }
        // Both kinds occur, ends with a bound and without, and margins of 0.
        #expect(counts[.impliedFreeSingleton, default: 0] >= 100 && counts[.boundedSingleton, default: 0] >= 100, "\(counts)")
        #expect(counts.count == 2 && finiteEnds >= 100 && openEnds >= 20 && zeroMargins >= 20, "\(counts), \(finiteEnds) finite ends, \(openEnds) open, \(zeroMargins) margins of 0")
        #expect(smallestCut >= 3e-3)
    }

    /// PRE-12.2: the two kinds beside the five of PRE-04 in one mix: the known point stays an
    /// optimal pair, and the bounds of the new kinds are what they were planted as.
    @Test func plantedImpliedFreeSingletonsHoldInAMixOfAllKinds() {
        var counts: [PlantedColumnKind: Int] = [:]
        var finiteEnds = 0
        var openEnds = 0
        var zeroMargins = 0
        var smallestCut = Double.infinity
        for seed in UInt64(0)..<100 {
            let planted = InstanceGenerator.planted(
                Self.plantingBase(seed), columns: 9, seed: seed, kinds: PlantedColumnKind.everyKind)
            Self.expectAnOptimalPair(planted, "seed \(seed)")
            for column in planted.plantedColumns {
                counts[column.kind, default: 0] += 1
                guard column.kind == .impliedFreeSingleton || column.kind == .boundedSingleton else { continue }
                Self.checkImpliedColumn(
                    planted, column, "seed \(seed), column \(column.index)", finiteEnds: &finiteEnds,
                    openEnds: &openEnds, zeroMargins: &zeroMargins, smallestCut: &smallestCut)
            }
        }
        #expect(counts[.impliedFreeSingleton, default: 0] >= 100 && counts[.boundedSingleton, default: 0] >= 50, "\(counts)")
    }

    /// PRE-12.2: the kinds of PRE-04 are drawn as before. `allCases` is the default mix and
    /// is still the five kinds in their order, and a mix asked for by name without the new
    /// kinds draws none of them.
    @Test func theDefaultMixOfPlantedColumnsIsTheFiveKindsOfBefore() {
        #expect(PlantedColumnKind.allCases == [.slack, .freeSingleton, .dominated, .duplicateProportional, .duplicateDominated])
        #expect(PlantedColumnKind.everyKind == PlantedColumnKind.allCases + [.impliedFreeSingleton, .boundedSingleton])
        for seed in UInt64(0)..<20 {
            let planted = InstanceGenerator.planted(Self.plantingBase(seed), columns: 9, seed: seed)
            #expect(!planted.plantedColumns.contains { $0.kind == .impliedFreeSingleton || $0.kind == .boundedSingleton })
        }
    }

    /// PRE-04.2: a planted free singleton comes with its row and compensated costs; the objective does not change.
    @Test func plantedFreeSingletonsKeepTheKnownPoint() {
        var maximizations = 0
        for seed in UInt64(0)..<100 {
            let base = Self.plantingBase(seed)
            let planted = InstanceGenerator.planted(base, columns: 4, seed: seed, kinds: [.freeSingleton])
            let lp = planted.lp
            Self.expectAnOptimalPair(planted, "seed \(seed)")
            #expect(planted.objective == base.objective && Array(planted.primal[..<base.lp.n]) == base.primal)
            #expect(
                abs(lp.objective(at: planted.primal) - planted.objective) <= Self.plantedPointTolerance,
                "seed \(seed): \(lp.objective(at: planted.primal)) against the known \(planted.objective)")
            if lp.sense == .maximize { maximizations += 1 }
            #expect(lp.m == base.lp.m + 4 && Array(planted.dual[..<base.lp.m]) == base.dual)
            #expect(planted.plantedColumns.map(\.index) == Array(base.lp.n..<(base.lp.n + 4)))
            #expect(planted.plantedColumns.compactMap(\.row) == Array(base.lp.m..<(base.lp.m + 4)))
            for column in planted.plantedColumns {
                #expect(column.kind == .freeSingleton && column.source == nil && column.factor == nil)
                guard let row = column.row else { continue }
                let t = column.index
                // A free column with one entry, in an equality row over columns of the base.
                #expect(lp.xl[t] == -.infinity && lp.xu[t] == .infinity && lp.c[t] != 0)
                let entries = Self.columnEntries(lp, t)
                #expect(entries.count == 1 && entries.first?.row == row && entries.first?.value != 0)
                #expect(lp.rl[row] == lp.ru[row] && lp.rl[row].isFinite)
                let others = Self.rowEntries(lp, row).filter { $0.col != t }
                #expect(!others.isEmpty && others.allSatisfy { $0.col < base.lp.n })
                // The dual of the row is γ/a: the reduced cost of t is 0.
                if let a = entries.first?.value {
                    #expect(abs(lp.c[t] - a * planted.dual[row]) <= Self.plantedPointTolerance)
                }
            }
            // The objective as a function of the old columns: at a point other than the known
            // one, with every t set by its row, it is the base's objective there.
            var other = planted.primal
            for j in 0..<base.lp.n where lp.xu[j] == .infinity { other[j] += 1 + Double(j % 3) }
            for column in planted.plantedColumns {
                guard let row = column.row else { continue }
                var rest = 0.0
                var a = 1.0
                for entry in Self.rowEntries(lp, row) {
                    if entry.col == column.index { a = entry.value } else { rest += entry.value * other[entry.col] }
                }
                other[column.index] = (lp.rl[row] - rest) / a
            }
            let expected = base.lp.objective(at: Array(other[..<base.lp.n]))
            #expect(
                abs(lp.objective(at: other) - expected) <= Self.plantedPointTolerance * max(1, abs(expected)),
                "seed \(seed): \(lp.objective(at: other)) against \(expected) away from the known point")
        }
        #expect(maximizations > 0)
    }

    /// PRE-04.3: a planted dominated column sits at its lower bound, and nothing asks it to leave.
    @Test func plantedDominatedColumnsKeepTheKnownPoint() {
        var costFree = 0
        var bounded = 0
        var positiveEntries = 0
        var negativeEntries = 0
        for seed in UInt64(0)..<100 {
            let base = Self.plantingBase(seed)
            let planted = InstanceGenerator.planted(base, columns: 4, seed: seed, kinds: [.dominated])
            let lp = planted.lp
            Self.expectAnOptimalPair(planted, "seed \(seed)")
            // The objective is unchanged: as a function of the old columns, and at the extended point.
            #expect(Array(lp.c[..<base.lp.n]) == base.lp.c && lp.c0 == base.lp.c0 && lp.sense == base.lp.sense)
            #expect(lp.objective(at: planted.primal) == base.lp.objective(at: base.primal), "seed \(seed)")
            #expect(planted.objective == base.objective && Array(planted.primal[..<base.lp.n]) == base.primal)
            // No row changed its bounds, and the rows keep their duals.
            #expect(lp.rl == base.lp.rl && lp.ru == base.lp.ru && planted.dual == base.dual)
            #expect(planted.plantedColumns.map(\.index) == Array(base.lp.n..<(base.lp.n + 4)))
            for column in planted.plantedColumns {
                #expect(column.kind == .dominated && column.row == nil && column.source == nil && column.factor == nil)
                let j = column.index
                #expect(lp.c[j] >= 0 && lp.xl[j] == 0 && lp.xu[j] > 0 && planted.primal[j] == 0)
                let entries = Self.columnEntries(lp, j)
                #expect(!entries.isEmpty)
                // With one entry and no cost it would be a slack, not a dominated column.
                #expect(entries.count > 1 || lp.c[j] > 0, "seed \(seed), column \(j)")
                for entry in entries {
                    if entry.value > 0 {
                        positiveEntries += 1
                        #expect(lp.rl[entry.row] == -.infinity, "seed \(seed), column \(j), row \(entry.row)")
                    } else {
                        negativeEntries += 1
                        #expect(lp.ru[entry.row] == .infinity, "seed \(seed), column \(j), row \(entry.row)")
                    }
                }
                if lp.c[j] == 0 { costFree += 1 }
                if lp.xu[j].isFinite { bounded += 1 }
            }
        }
        #expect(positiveEntries > 100 && negativeEntries > 100, "\(positiveEntries) positive, \(negativeEntries) negative")
        #expect(costFree > 0 && bounded > 100 && bounded < 300, "\(costFree) without cost, \(bounded) with an upper bound")
    }

    /// The kinds of PRE-04 together: slacks and dominated columns never share a row, and
    /// columns planted on an instance with planted rows leave those rows and their sources alone.
    @Test func plantedColumnsKeepThePlantedRows() {
        for seed in UInt64(0)..<100 {
            let base = Self.plantingBase(seed)
            let withRows = InstanceGenerator.planted(base, rows: 5, seed: seed)
            let planted = InstanceGenerator.planted(withRows, columns: 6, seed: seed &+ 1_000)
            let lp = planted.lp
            Self.expectAnOptimalPair(planted, "seed \(seed)")
            #expect(abs(lp.objective(at: planted.primal) - planted.objective) <= Self.plantedPointTolerance, "seed \(seed)")
            #expect(planted.plantedRows == withRows.plantedRows && planted.plantedColumns.count == 6)
            // Every planted row, and the source of every duplicate, is as it was.
            for row in withRows.plantedRows {
                for i in [row.index] + (row.source.map { [$0] } ?? []) {
                    #expect(Self.rowEntries(lp, i).map(\.col) == Self.rowEntries(withRows.lp, i).map(\.col), "seed \(seed), row \(i)")
                    #expect(lp.rl[i] == withRows.lp.rl[i] && lp.ru[i] == withRows.lp.ru[i], "seed \(seed), row \(i)")
                }
            }
            // A slack's row holds no dominated column; a dominated column's rows hold no slack.
            let slackRows = Set(planted.plantedColumns.filter { $0.kind == .slack }.compactMap(\.row))
            for column in planted.plantedColumns where column.kind == .dominated {
                #expect(Self.columnEntries(lp, column.index).allSatisfy { !slackRows.contains($0.row) }, "seed \(seed)")
            }
        }
    }

    /// How far the entries and the cost of a duplicate column may be from the factor times its
    /// source's: the relative tolerance of rule P8's comparison (specification v0.2 §7.2).
    private static let proportionalityTolerance = 1e-10

    /// PRE-04.4: a proportional duplicate shares the range and the value of its source; the objective does not change.
    @Test func plantedProportionalDuplicatesKeepTheKnownPoint() {
        var atZero = 0
        var atDelta = 0
        var between = 0
        var factors: Set<Double> = []
        for seed in UInt64(0)..<100 {
            let base = Self.plantingBase(seed)
            let planted = InstanceGenerator.planted(base, columns: 4, seed: seed, kinds: [.duplicateProportional])
            let lp = planted.lp
            Self.expectAnOptimalPair(planted, "seed \(seed)")
            // The objective: as a function of the old columns, and at the extended point.
            #expect(Array(lp.c[..<base.lp.n]) == base.lp.c && lp.c0 == base.lp.c0 && planted.objective == base.objective)
            #expect(
                abs(lp.objective(at: planted.primal) - planted.objective) <= Self.plantedPointTolerance,
                "seed \(seed): \(lp.objective(at: planted.primal)) against the known \(planted.objective)")
            #expect(lp.m == base.lp.m && lp.rl == base.lp.rl && lp.ru == base.lp.ru && planted.dual == base.dual)
            #expect(planted.plantedColumns.map(\.index) == Array(base.lp.n..<(base.lp.n + 4)))
            #expect(Set(planted.plantedColumns.compactMap(\.source)).count == 4, "seed \(seed): a source copied twice")
            for column in planted.plantedColumns {
                #expect(column.kind == .duplicateProportional && column.row == nil)
                guard let j = column.source, let factor = column.factor else {
                    Issue.record("seed \(seed), column \(column.index): a duplicate without its source or factor")
                    continue
                }
                let k = column.index
                factors.insert(factor)
                #expect(j < base.lp.n && factor > 0)
                // Rule P8's comparison: the same rows, a constant ratio, the same ratio of the costs.
                let copy = Self.columnEntries(lp, k)
                let original = Self.columnEntries(lp, j)
                #expect(!copy.isEmpty && copy.map(\.row) == original.map(\.row))
                for (ours, theirs) in zip(copy, original) {
                    #expect(abs(ours.value / theirs.value - factor) <= Self.proportionalityTolerance * factor)
                }
                #expect(abs(lp.c[k] - factor * lp.c[j]) <= Self.proportionalityTolerance * abs(factor * lp.c[j]))
                // z = x_j + λ·x_k keeps the range and the value that x_j had.
                let delta = lp.xu[k]
                #expect(lp.xl[k] == 0 && delta > 0 && delta.isFinite && lp.xl[j] == base.lp.xl[j] && lp.xl[j] < lp.xu[j])
                if base.lp.xu[j].isFinite {
                    #expect(abs(lp.xu[j] + factor * delta - base.lp.xu[j]) <= Self.activityBoundTolerance * max(1, abs(base.lp.xu[j])))
                } else {
                    #expect(lp.xu[j] == .infinity)
                }
                let z = planted.primal[j] + factor * planted.primal[k]
                #expect(abs(z - base.primal[j]) <= Self.activityBoundTolerance * max(1, abs(base.primal[j])), "seed \(seed), column \(k)")
                if planted.primal[k] == 0 { atZero += 1 } else if planted.primal[k] == delta { atDelta += 1 } else { between += 1 }
            }
            // No other column moved.
            let sources = Set(planted.plantedColumns.compactMap(\.source))
            #expect((0..<base.lp.n).allSatisfy { sources.contains($0) || planted.primal[$0] == base.primal[$0] })
        }
        // Every way of splitting the value occurs, and every factor.
        #expect(atZero > 20 && atDelta > 5 && between > 20, "\(atZero) at 0, \(atDelta) at δ, \(between) between")
        #expect(factors == [2, 0.5, 3])
    }

    /// PRE-04.5: a dominated duplicate costs more than its source, which has no upper bound, and stays at 0.
    @Test func plantedDominatedDuplicatesKeepTheKnownPoint() {
        var factors: Set<Double> = []
        var maximizations = 0
        for seed in UInt64(0)..<100 {
            let base = Self.plantingBase(seed)
            let planted = InstanceGenerator.planted(base, columns: 4, seed: seed, kinds: [.duplicateDominated])
            let lp = planted.lp
            Self.expectAnOptimalPair(planted, "seed \(seed)")
            // The objective and the old columns are unchanged, to the last bit.
            #expect(Array(lp.c[..<base.lp.n]) == base.lp.c && lp.c0 == base.lp.c0 && planted.objective == base.objective)
            #expect(lp.objective(at: planted.primal) == base.lp.objective(at: base.primal), "seed \(seed)")
            #expect(Array(planted.primal[..<base.lp.n]) == base.primal)
            #expect(Array(lp.xl[..<base.lp.n]) == base.lp.xl && Array(lp.xu[..<base.lp.n]) == base.lp.xu)
            #expect(lp.m == base.lp.m && lp.rl == base.lp.rl && lp.ru == base.lp.ru && planted.dual == base.dual)
            #expect(planted.plantedColumns.map(\.index) == Array(base.lp.n..<(base.lp.n + 4)))
            #expect(Set(planted.plantedColumns.compactMap(\.source)).count == 4, "seed \(seed): a source copied twice")
            if lp.sense == .maximize { maximizations += 1 }
            let d = lp.reducedCosts(forDuals: planted.dual)
            for column in planted.plantedColumns {
                #expect(column.kind == .duplicateDominated && column.row == nil)
                guard let j = column.source, let factor = column.factor else {
                    Issue.record("seed \(seed), column \(column.index): a duplicate without its source or factor")
                    continue
                }
                let k = column.index
                factors.insert(factor)
                #expect(j < base.lp.n && factor > 0 && lp.xu[j] == .infinity)
                let copy = Self.columnEntries(lp, k)
                let original = Self.columnEntries(lp, j)
                #expect(!copy.isEmpty && copy.map(\.row) == original.map(\.row))
                for (ours, theirs) in zip(copy, original) {
                    #expect(abs(ours.value / theirs.value - factor) <= Self.proportionalityTolerance * factor)
                }
                // In [0, δ] at 0; a unit of z costs more through the copy (c_k/λ against c_j,
                // minimization form), far beyond the tolerance that would call the costs proportional.
                #expect(lp.xl[k] == 0 && lp.xu[k] > 0 && lp.xu[k].isFinite && planted.primal[k] == 0)
                #expect(lp.c[k] / factor > lp.c[j])
                #expect(abs(lp.c[k] - factor * lp.c[j]) > 1e6 * Self.proportionalityTolerance * max(1, abs(factor * lp.c[j])))
                // The copy's reduced cost is positive: nothing asks it to leave 0.
                #expect(d[k] > 0, "seed \(seed), column \(k): d = \(d[k])")
            }
        }
        #expect(factors == [2, 0.5, 3] && maximizations > 0)
    }

    /// PRE-04.6: the seed mixes the five kinds and lists every planted column; the planted problem,
    /// solved without presolve, has the objective of the instance it was built from.
    @Test func plantedColumnsDoNotMoveTheOptimum() async throws {
        var occurrences: [PlantedColumnKind: Int] = [:]
        var firstKinds: Set<PlantedColumnKind> = []
        var single: Set<PlantedColumnKind> = []
        var withRowsAndColumns = 0
        var maximizations = 0
        for seed in UInt64(0)..<100 {
            let base = Self.plantingBase(seed)
            let columns = 5 + Int(seed % 6)
            // One seed in three plants rows first, then columns on the same instance.
            let planted: PlantedInstance
            if seed % 3 == 0 {
                let withRows = InstanceGenerator.planted(base, rows: 3 + Int(seed % 4), seed: seed)
                planted = InstanceGenerator.planted(withRows, columns: columns, seed: seed &+ 500)
                #expect(planted.plantedRows == withRows.plantedRows && !planted.plantedRows.isEmpty)
                #expect(InstanceGenerator.planted(withRows, columns: columns, seed: seed &+ 500).lp == planted.lp)
            } else {
                planted = InstanceGenerator.planted(base, columns: columns, seed: seed)
                #expect(planted.plantedRows.isEmpty)
                #expect(InstanceGenerator.planted(base, columns: columns, seed: seed).lp == planted.lp)
            }
            let lp = planted.lp
            if !planted.plantedRows.isEmpty && !planted.plantedColumns.isEmpty { withRowsAndColumns += 1 }
            if lp.sense == .maximize { maximizations += 1 }
            // Every planted column is listed, with a kind, in index order.
            #expect(planted.plantedColumns.map(\.index) == Array(base.lp.n..<(base.lp.n + columns)))
            #expect(lp.n == base.lp.n + columns && planted.objective == base.objective)
            for column in planted.plantedColumns { occurrences[column.kind, default: 0] += 1 }
            #expect(
                Set(planted.plantedColumns.map(\.kind)).count == PlantedColumnKind.allCases.count,
                "seed \(seed): only \(planted.plantedColumns.map(\.kind))")
            if let first = planted.plantedColumns.first { firstKinds.insert(first.kind) }
            single.formUnion(InstanceGenerator.planted(base, columns: 1, seed: seed).plantedColumns.map(\.kind))
            Self.expectAnOptimalPair(planted, "seed \(seed)")
            // The optimum did not move.
            let analysis = try await Simplex(presolve: false).solve(lp)
            #expect(analysis.status == .optimal, "seed \(seed): \(analysis.status)")
            let objective = try #require(analysis.objectiveValue, "seed \(seed): no objective")
            #expect(
                abs(objective - planted.objective) <= Self.plantedPointTolerance * max(1, abs(planted.objective)),
                "seed \(seed) (\(lp.sense)): returned \(objective), known \(planted.objective), rows \(planted.plantedRows), columns \(planted.plantedColumns)")
        }
        for kind in PlantedColumnKind.allCases {
            #expect(occurrences[kind, default: 0] >= 50, "\(kind): \(occurrences[kind, default: 0]) columns")
        }
        // The seed orders the kinds and chooses them when there are fewer columns than kinds.
        #expect(firstKinds.count == PlantedColumnKind.allCases.count, "first columns: only \(firstKinds)")
        #expect(single.count == PlantedColumnKind.allCases.count, "one column: only \(single)")
        #expect(withRowsAndColumns >= 20 && maximizations > 0, "\(withRowsAndColumns) instances with planted rows and columns")
        // No columns asked for: the instance comes back, whatever the kinds.
        let base = Self.plantingBase(0)
        let none = InstanceGenerator.planted(base, columns: 0, seed: 0, kinds: [])
        #expect(none.lp == base.lp && none.primal == base.primal && none.dual == base.dual && none.plantedColumns.isEmpty)
    }

    /// Whether lowering (`down`) or raising column `j` can violate a row: an entry that moves a
    /// row toward a finite bound. Without such a lock and with a cost of the right sign, rule
    /// P4 fixes the column.
    private static func isLocked(_ lp: CompiledLP, _ j: Int, down: Bool) -> Bool {
        columnEntries(lp, j).contains { entry in
            (entry.value > 0) == down ? lp.rl[entry.row] > -.infinity : lp.ru[entry.row] < .infinity
        }
    }

    /// Whether columns `j` and `q` have their entries in the same rows with a constant ratio,
    /// to the tolerance of rule P8.
    private static func areProportional(_ lp: CompiledLP, _ j: Int, _ q: Int) -> Bool {
        let first = columnEntries(lp, j)
        let second = columnEntries(lp, q)
        guard !first.isEmpty, first.map(\.row) == second.map(\.row) else { return false }
        let ratio = second[0].value / first[0].value
        return zip(first, second).allSatisfy { abs($1.value / $0.value - ratio) <= proportionalityTolerance * abs(ratio) }
    }

    /// The kinds of PRE-04 together, on instances with planted rows: every listed column has the
    /// structure of its kind, and a duplicate's source is one that only rule P8 takes.
    @Test func plantedColumnsKeepTheirStructureInAMix() {
        var occurrences: [PlantedColumnKind: Int] = [:]
        for seed in UInt64(0)..<100 {
            let base = Self.plantingBase(seed)
            let withRows = InstanceGenerator.planted(base, rows: 3 + Int(seed % 4), seed: seed)
            let planted = InstanceGenerator.planted(withRows, columns: 5 + Int(seed % 6), seed: seed &+ 2_000)
            let lp = planted.lp
            Self.expectAnOptimalPair(planted, "seed \(seed)")
            for column in planted.plantedColumns {
                occurrences[column.kind, default: 0] += 1
                let k = column.index
                let entries = Self.columnEntries(lp, k)
                let label: Comment = "seed \(seed), column \(k) (\(column.kind))"
                switch column.kind {
                case .slack, .freeSingleton:
                    // One entry, in `row`, which is an equality: `= 0` for a slack.
                    #expect(column.source == nil && column.factor == nil, label)
                    guard let row = column.row else { Issue.record(label); continue }
                    #expect(entries.count == 1 && entries.first?.row == row, label)
                    #expect(lp.rl[row] == lp.ru[row] && lp.rl[row].isFinite, label)
                    if column.kind == .slack {
                        #expect(lp.rl[row] == 0 && lp.c[k] == 0 && lp.xl[k] < lp.xu[k], label)
                        // A slack free on both sides would be a free column singleton.
                        #expect(lp.xl[k].isFinite || lp.xu[k].isFinite, label)
                    } else {
                        #expect(lp.xl[k] == -.infinity && lp.xu[k] == .infinity && lp.c[k] != 0, label)
                    }
                case .impliedFreeSingleton, .boundedSingleton, .doubleton:
                    // PRE-12.2, and MPR-03.7 for the doubleton: not in the default mix, which
                    // this test draws.
                    Issue.record(label)
                case .dominated:
                    #expect(column.row == nil && column.source == nil && column.factor == nil, label)
                    #expect(lp.c[k] >= 0 && lp.xl[k] == 0 && !entries.isEmpty && (entries.count > 1 || lp.c[k] > 0), label)
                    for entry in entries {
                        #expect(entry.value > 0 ? lp.rl[entry.row] == -.infinity : lp.ru[entry.row] == .infinity, label)
                    }
                case .duplicateProportional, .duplicateDominated:
                    #expect(column.row == nil, label)
                    guard let j = column.source, let factor = column.factor else { Issue.record(label); continue }
                    // λ times the source in exactly the same rows.
                    let original = Self.columnEntries(lp, j)
                    #expect(entries.map(\.row) == original.map(\.row) && factor > 0, label)
                    for (ours, theirs) in zip(entries, original) {
                        #expect(abs(ours.value / theirs.value - factor) <= Self.proportionalityTolerance * factor, label)
                    }
                    let scaled = factor * lp.c[j]
                    if column.kind == .duplicateProportional {
                        #expect(abs(lp.c[k] - scaled) <= Self.proportionalityTolerance * abs(scaled), label)
                    } else {
                        #expect(lp.c[k] - scaled > Self.proportionalityTolerance * max(1, abs(scaled)), label)
                        #expect(lp.xu[j] == .infinity && planted.primal[k] == 0, label)
                    }
                    #expect(lp.xl[k] == 0 && lp.xu[k] > 0 && lp.xu[k].isFinite, label)
                    // The pair is rule P8's alone: the source is proportional to no other column,
                    // and rule P4 fixes neither the source nor the copy.
                    #expect(original.count >= 2, label)
                    for q in 0..<lp.n where q != j && q != k {
                        #expect(!Self.areProportional(lp, j, q), "seed \(seed): column \(q) is proportional to the source \(j) of column \(k)")
                    }
                    for column in [j, k] {
                        #expect(Self.isLocked(lp, column, down: true) || lp.c[column] < 0, "seed \(seed), column \(column): rule P4 fixes it at its lower bound")
                        #expect(Self.isLocked(lp, column, down: false) || lp.c[column] > 0, "seed \(seed), column \(column): rule P4 fixes it at its upper bound")
                    }
                }
            }
        }
        for kind in PlantedColumnKind.allCases {
            #expect(occurrences[kind, default: 0] >= 50, "\(kind): \(occurrences[kind, default: 0]) columns")
        }
    }

    /// What one part of the sweep of `plantingColumnsOnSmallBasesNeverTraps` saw.
    private struct PlantingTally: Sendable {
        var plantings = 0
        /// Requests that came out with fewer columns than asked for.
        var short = 0
        /// Requests for both kinds of a competing pair, and two columns or more, that came out
        /// with one of the two only: slack and dominated column, the two duplicates.
        var contestedRows = 0
        var contestedSources = 0
        /// Planted columns per kind, in the order of `PlantedColumnKind.allCases`.
        var occurrences = [Int](repeating: 0, count: PlantedColumnKind.allCases.count)
        var defects: [String] = []
    }

    /// The sweep on the bases of one shape and one option of the generator: 20 seeds, every
    /// non-empty set of kinds, 1 to 6 columns, on the base and on the base with two planted rows.
    private static func plantingSweep(rows m: Int, columns n: Int, variant: Int) -> PlantingTally {
        var tally = PlantingTally()
        var options = ConstructedOptions()
        options.degenerate = variant == 1
        options.freeColumns = variant == 2
        options.rangeRows = variant == 3
        options.maximize = variant == 4
        for seed in UInt64(0)..<20 {
            let base = InstanceGenerator.constructedOptimum(rows: m, columns: n, seed: 9_000 + seed, options: options)
            let withRows = InstanceGenerator.planted(base, rows: 2, seed: seed)
            for mask in 1..<(1 << PlantedColumnKind.allCases.count) {
                let kinds = PlantedColumnKind.allCases.enumerated().filter { (mask >> $0.offset) & 1 == 1 }.map(\.element)
                for columns in 1...6 {
                    for onRows in [false, true] {
                        let planted = onRows
                            ? InstanceGenerator.planted(withRows, columns: columns, seed: seed, kinds: kinds)
                            : InstanceGenerator.planted(base, columns: columns, seed: seed, kinds: kinds)
                        tally.plantings += 1
                        let got = planted.plantedColumns.map(\.kind)
                        if got.count < columns { tally.short += 1 }
                        for kind in got { tally.occurrences[PlantedColumnKind.allCases.firstIndex(of: kind) ?? 0] += 1 }
                        if columns >= 2 && kinds.contains(.slack) && kinds.contains(.dominated)
                            && got.contains(.slack) != got.contains(.dominated) { tally.contestedRows += 1 }
                        if columns >= 2 && kinds.contains(.duplicateProportional) && kinds.contains(.duplicateDominated)
                            && got.contains(.duplicateProportional) != got.contains(.duplicateDominated) { tally.contestedSources += 1 }
                        var defect = optimalPairDefect(planted)
                        // A free singleton can always be planted, so with it the count is the one asked for.
                        if got.count > columns || (kinds.contains(.freeSingleton) && got.count != columns) { defect = "\(got.count) columns for \(columns)" }
                        if planted.lp.n != base.lp.n + got.count || !got.allSatisfy({ kinds.contains($0) }) { defect = "the list does not match" }
                        if onRows && planted.plantedRows != withRows.plantedRows { defect = "the planted rows are not carried over" }
                        if got.isEmpty && planted.lp != (onRows ? withRows.lp : base.lp) { defect = "nothing planted, and the problem changed" }
                        if let defect, tally.defects.count < 3 {
                            tally.defects.append("m \(m), n \(n), variant \(variant), seed \(seed), kinds \(kinds), columns \(columns), rows \(onRows): \(defect)")
                        }
                    }
                }
            }
        }
        return tally
    }

    /// Planting columns never traps, whatever the kinds and the count asked for: on the smallest
    /// bases (1 to 3 rows, 2 to 5 columns, each option of the generator), for every non-empty
    /// set of kinds, with and without planted rows. What cannot be planted is left out, and what
    /// is planted keeps the optimal pair. The shapes run side by side: the sweep is 446,400 plantings.
    @Test func plantingColumnsOnSmallBasesNeverTraps() async {
        let total = await withTaskGroup(of: PlantingTally.self) { group in
            for m in 1...3 {
                for n in 2...5 {
                    for variant in 0..<5 { group.addTask { Self.plantingSweep(rows: m, columns: n, variant: variant) } }
                }
            }
            var total = PlantingTally()
            for await part in group {
                total.plantings += part.plantings
                total.short += part.short
                total.contestedRows += part.contestedRows
                total.contestedSources += part.contestedSources
                for k in total.occurrences.indices { total.occurrences[k] += part.occurrences[k] }
                total.defects += part.defects
            }
            return total
        }
        #expect(total.defects.isEmpty, "\(total.defects.sorted().prefix(5))")
        // The loop is not empty: every kind is planted, some requests come out short, and the
        // kinds that compete for a row or for a source column do meet with one between them.
        #expect(total.plantings == 3 * 4 * 5 * 20 * 31 * 6 * 2 && total.short > 0)
        #expect(total.contestedRows > 0 && total.contestedSources > 0, "\(total.contestedRows) and \(total.contestedSources)")
        for (k, kind) in PlantedColumnKind.allCases.enumerated() {
            #expect(total.occurrences[k] > 1_000, "\(kind): \(total.occurrences[k]) columns")
        }
    }

    /// The first `count` seeds whose certificate base the presolve reduces without recording a
    /// column of the base itself as improving forever, and the seeds left out before them. A
    /// base with such a record (the open finding `noColumnOfAPlantedProblemIsRecordedAsImprovingForever`)
    /// is answered from the record whatever is planted on it, so it cannot show a plant.
    private static func certificateBases(_ count: Int) -> (kept: [(seed: UInt64, base: PlantedInstance)], leftOut: [UInt64]) {
        var kept: [(seed: UInt64, base: PlantedInstance)] = []
        var leftOut: [UInt64] = []
        var seed: UInt64 = 0
        while kept.count < count && seed < UInt64(4 * count) {
            let base = InstanceGenerator.certificateBase(seed)
            if Presolve.run(base.lp).unboundedColumn == nil { kept.append((seed, base)) } else { leftOut.append(seed) }
            seed += 1
        }
        return (kept, leftOut)
    }

    /// PRE-18.1: the two plants reach the engine. On planted bases (rules beyond v0.1 fire)
    /// the presolve reduces, records no column that improves forever, and leaves every row
    /// and column of the plant in the reduced problem.
    @Test func plantedCertificateInstancesSurvivePresolve() {
        var maximizations = 0
        var roles: Set<[Int]> = []
        let bases = Self.certificateBases(50)
        print("PRE-18.1 bases: seeds left out, the presolve records a column of the base itself as improving forever: \(bases.leftOut)")
        #expect(bases.kept.count == 50)
        for (seed, base) in bases.kept {
            if base.lp.sense == .maximize { maximizations += 1 }
            let plants = [
                ("infeasible", InstanceGenerator.plantedInfeasible(base, seed: seed), 2, 2),
                ("unbounded", InstanceGenerator.plantedUnbounded(base, seed: seed), 3, 3),
            ]
            for (name, plant, columns, rows) in plants {
                let lp = plant.lp
                #expect(lp.n == base.lp.n + columns && lp.m == base.lp.m + rows, "\(name), seed \(seed)")
                #expect(plant.columns.sorted() == Array(base.lp.n..<lp.n) && plant.rows.sorted() == Array(base.lp.m..<lp.m))
                // The seed places and scales nothing: the same seed gives the same problem.
                let again = name == "infeasible"
                    ? InstanceGenerator.plantedInfeasible(base, seed: seed) : InstanceGenerator.plantedUnbounded(base, seed: seed)
                #expect(again.lp == lp)
                if name == "unbounded" {
                    roles.insert(plant.columns.map { $0 - base.lp.n })
                    // The cost −1 on u in the minimization form, and the direction (1, 1, 1) keeps the rows.
                    #expect(lp.c[plant.columns[0]] == -1 && lp.c[plant.columns[1]] == 0 && lp.c[plant.columns[2]] == 0)
                    for i in plant.rows {
                        let entries = Self.rowEntries(lp, i)
                        #expect(entries.count == 2 && entries.reduce(0) { $0 + $1.value } == 0 && lp.ru[i] == 5)
                    }
                }
                let pre = Presolve.run(lp)
                #expect(pre.outcome == .reduced, "\(name), seed \(seed): \(pre.outcome)")
                #expect(pre.usedRulesBeyondV01, "\(name), seed \(seed)")
                #expect(pre.unboundedColumn == nil, "\(name), seed \(seed)")
                let keptColumns = Set(pre.columnOrigin.map { Int($0) })
                let keptRows = Set(pre.rowOrigin.map { Int($0) })
                #expect(plant.columns.allSatisfy { keptColumns.contains($0) }, "\(name), seed \(seed): a column of the plant is gone")
                #expect(plant.rows.allSatisfy { keptRows.contains($0) }, "\(name), seed \(seed): a row of the plant is gone")
            }
        }
        // The loop is not empty of what it names: bases that maximize, and the seed moves the letters.
        #expect(maximizations > 0 && roles.count > 1, "\(maximizations) maximizations, \(roles.count) placings")
    }

    /// PRE-18.1, the row's own unbounded plant (`u − v ≤ 5`, cost −1 on u): the presolve
    /// decides it by its own record. Row PRE-18.1 says "neither is decided by presolve";
    /// for this plant that is false, and this test holds what was measured.
    @Test func theUnboundedPlantOfTheRowIsDecidedByThePresolveItself() {
        var recorded = 0
        var outcomes: [String: Int] = [:]
        for (seed, base) in Self.certificateBases(50).kept {
            let plant = InstanceGenerator.plantedUnboundedBySlack(base, seed: seed)
            #expect(plant.lp.n == base.lp.n + 2 && plant.lp.m == base.lp.m + 1)
            let pre = Presolve.run(plant.lp)
            outcomes["\(pre.outcome)", default: 0] += 1
            if pre.unboundedColumn != nil { recorded += 1 }
            #expect(pre.unboundedColumn == plant.columns[0], "seed \(seed): \(String(describing: pre.unboundedColumn))")
            #expect(!pre.rowOrigin.contains(Int32(plant.rows[0])), "seed \(seed): the row of the plant is still there")
        }
        print("PRE-18.1 plantedUnboundedBySlack: unboundedColumn set on \(recorded) of 50 seeds; outcomes \(outcomes.sorted { $0.key < $1.key })")
        #expect(recorded == 50)
    }
}

// MARK: - MPR-03.7: planted doubletons

extension FixtureTests {
    /// MPR-03.7: a planted doubleton comes with its equation of two columns, a cost and one
    /// or two entries in rows of the base, whose bounds follow; on 100 seeds the known
    /// point violates nothing by more than 1e-9, it is with the known duals an optimal
    /// pair, and the objective is the base's. The same on a mix of every kind (20 seeds),
    /// where the doubletons are planted last and on top.
    @Test func plantedDoubletonsKeepTheKnownPoint() {
        var maximizations = 0
        var columns = 0
        var withTwoEntries = 0
        var withAnInfiniteBound = 0
        var worst = 0.0
        for seed in UInt64(0)..<100 {
            let base = Self.plantingBase(seed)
            let planted = InstanceGenerator.planted(base, columns: 4, seed: seed, kinds: [.doubleton])
            let lp = planted.lp
            Self.expectAnOptimalPair(planted, "seed \(seed)")
            let violation = lp.maxViolation(at: planted.primal)
            worst = max(worst, violation.bounds, violation.rows)
            #expect(violation.bounds <= 1e-9 && violation.rows <= 1e-9, "seed \(seed): \(violation)")
            #expect(planted.objective == base.objective && Array(planted.primal[..<base.lp.n]) == base.primal)
            #expect(
                abs(lp.objective(at: planted.primal) - planted.objective) <= Self.plantedPointTolerance,
                "seed \(seed): \(lp.objective(at: planted.primal)) against the known \(planted.objective)")
            if lp.sense == .maximize { maximizations += 1 }
            #expect(lp.m == base.lp.m + 4 && Array(planted.dual[..<base.lp.m]) == base.dual, "seed \(seed)")
            #expect(planted.plantedColumns.map(\.index) == Array(base.lp.n..<(base.lp.n + 4)), "seed \(seed)")
            #expect(planted.plantedColumns.compactMap(\.row) == Array(base.lp.m..<(base.lp.m + 4)), "seed \(seed)")
            #expect(lp.integerColumns == base.lp.integerColumns)
            var partners = Set<Int>()
            var entered = Set<Int>()
            for column in planted.plantedColumns {
                columns += 1
                #expect(column.kind == .doubleton && column.factor == nil)
                guard let row = column.row, let partner = column.source else {
                    Issue.record("seed \(seed): a doubleton without its row or its partner")
                    continue
                }
                let t = column.index
                partners.insert(partner)
                // The equation: two columns, a column of the base and t, both entries not 0.
                let equation = Self.rowEntries(lp, row)
                #expect(equation.map(\.col) == [partner, t] && partner < base.lp.n, "seed \(seed), column \(t)")
                #expect(equation.allSatisfy { $0.value != 0 } && lp.rl[row] == lp.ru[row] && lp.rl[row].isFinite)
                #expect(base.lp.xl[partner] < base.lp.xu[partner], "seed \(seed): the partner \(partner) is fixed")
                // t: a cost, a value strictly inside its bounds, and one or two entries in
                // rows of the base beside the equation.
                let entries = Self.columnEntries(lp, t)
                let others = entries.filter { $0.row != row }
                #expect(entries.count == others.count + 1 && (1...2).contains(others.count), "seed \(seed), column \(t)")
                #expect(others.allSatisfy { $0.row < base.lp.m && $0.value != 0 }, "seed \(seed), column \(t)")
                if others.count == 2 { withTwoEntries += 1 }
                let value = planted.primal[t]
                #expect(lp.c[t] != 0 && lp.xl[t] < value && value < lp.xu[t], "seed \(seed), column \(t)")
                if lp.xl[t] == -.infinity || lp.xu[t] == .infinity { withAnInfiniteBound += 1 }
                // The bounds of those rows moved by the entry times t's value, and each row
                // of the base took one such entry at most.
                for entry in others {
                    #expect(entered.insert(entry.row).inserted, "seed \(seed): row \(entry.row) holds two planted columns")
                    let shift = entry.value * value
                    #expect(lp.rl[entry.row] == base.lp.rl[entry.row] + shift, "seed \(seed), row \(entry.row)")
                    #expect(lp.ru[entry.row] == base.lp.ru[entry.row] + shift, "seed \(seed), row \(entry.row)")
                }
            }
            // Nothing else of the base moved: the other row bounds, the bounds of every
            // column, and every cost but the partners'.
            for i in 0..<base.lp.m where !entered.contains(i) {
                #expect(lp.rl[i] == base.lp.rl[i] && lp.ru[i] == base.lp.ru[i], "seed \(seed), row \(i)")
            }
            #expect(Array(lp.xl[..<base.lp.n]) == base.lp.xl && Array(lp.xu[..<base.lp.n]) == base.lp.xu)
            for j in 0..<base.lp.n where !partners.contains(j) {
                #expect(lp.c[j] == base.lp.c[j], "seed \(seed), column \(j)")
            }
        }
        print(
            "MPR-03.7 plantedDoubletonsKeepTheKnownPoint: \(columns) doubletons on 100 bases, \(withTwoEntries) with"
                + " two entries beside the equation, \(withAnInfiniteBound) with an infinite bound; largest violation"
                + " \(worst)")
        #expect(columns == 400 && maximizations > 0 && withTwoEntries > 50 && withAnInfiniteBound > 50)

        // On top of a mix of every other kind: still an optimal pair, the plants of before
        // as they were, and each equation closed to them.
        var onTop = 0
        for seed in UInt64(0)..<20 {
            let base = Self.plantingBase(seed)
            let rows = InstanceGenerator.planted(base, rows: 4, seed: seed, kinds: PlantedRowKind.allCases)
            let mix = InstanceGenerator.planted(rows, columns: 5, seed: seed, kinds: PlantedColumnKind.everyKind)
            let planted = InstanceGenerator.planted(mix, columns: 3, seed: seed &+ 77, kinds: [.doubleton])
            Self.expectAnOptimalPair(planted, "seed \(seed), on a mix")
            #expect(planted.objective == base.objective, "seed \(seed), on a mix")
            #expect(Array(planted.plantedColumns.prefix(mix.plantedColumns.count)) == mix.plantedColumns)
            #expect(planted.plantedRows == mix.plantedRows)
            for column in planted.plantedColumns.dropFirst(mix.plantedColumns.count) {
                onTop += 1
                guard let row = column.row, let partner = column.source else { continue }
                #expect(column.kind == .doubleton && partner < base.lp.n, "seed \(seed), on a mix")
                #expect(Self.rowEntries(planted.lp, row).map(\.col) == [partner, column.index], "seed \(seed), on a mix")
                // Its entries beside the equation: in rows of the base that held no planted column.
                #expect(!mix.plantedColumns.contains { $0.source == partner }, "seed \(seed): the partner has a duplicate")
                for entry in Self.columnEntries(planted.lp, column.index) where entry.row != row {
                    guard entry.row < mix.lp.m else {
                        Issue.record("seed \(seed), on a mix: an entry in the new row \(entry.row)")
                        continue
                    }
                    #expect(Self.rowEntries(mix.lp, entry.row).allSatisfy { $0.col < base.lp.n }, "seed \(seed), on a mix")
                    #expect(!mix.plantedRows.contains { $0.index == entry.row || $0.source == entry.row })
                }
            }
            // `everyKind` does not hold the kind: a mix drawn from it has no doubleton.
            #expect(!mix.plantedColumns.contains { $0.kind == .doubleton })
        }
        print("MPR-03.7 plantedDoubletonsKeepTheKnownPoint: \(onTop) doubletons on top of 20 mixes")
        #expect(onTop > 0)
        #expect(PlantedColumnKind.plantable == PlantedColumnKind.everyKind + [.doubleton])
        #expect(!PlantedColumnKind.everyKind.contains(.doubleton) && !PlantedColumnKind.allCases.contains(.doubleton))
    }
}
