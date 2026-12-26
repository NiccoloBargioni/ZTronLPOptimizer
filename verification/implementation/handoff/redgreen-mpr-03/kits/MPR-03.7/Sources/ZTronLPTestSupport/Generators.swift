// Random-instance generators (specification §14.1, oracle 1) and a seeded generator.

import ZTronLPCore

/// SplitMix64: a small, fast generator whose stream depends only on the seed, so every test
/// that uses it is reproducible.
public struct SeededGenerator: RandomNumberGenerator, Sendable {
    private var state: UInt64

    public init(seed: UInt64) {
        state = seed &+ 0x9E37_79B9_7F4A_7C15
    }

    public mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }

    /// Uniform in [0, 1).
    public mutating func uniform() -> Double {
        Double(next() >> 11) * (1.0 / 9_007_199_254_740_992.0)
    }

    /// Uniform in the range.
    public mutating func uniform(in range: ClosedRange<Double>) -> Double {
        range.lowerBound + (range.upperBound - range.lowerBound) * uniform()
    }

    /// Uniform integer in the range.
    public mutating func integer(in range: ClosedRange<Int>) -> Int {
        Int.random(in: range, using: &self)
    }

    /// True with probability `p`.
    public mutating func chance(_ p: Double) -> Bool {
        uniform() < p
    }
}

/// An LP whose optimum is known by construction.
public struct ConstructedInstance: Sendable {
    public let lp: CompiledLP
    /// An optimal primal solution.
    public let primal: [Double]
    /// Optimal row duals, minimization form (`c − Aᵀy` is the reduced-cost vector).
    public let dual: [Double]
    /// The optimal objective, in the model's own sense.
    public let objective: Double
    public let seed: UInt64
}

/// The structure of a planted row: exactly what one presolve rule of specification v0.2 §7.2 removes.
public enum PlantedRowKind: String, Sendable, CaseIterable {
    /// A nonzero multiple of a row of the base instance, with the scaled bounds or looser ones (rule P7).
    case duplicate
    /// A row whose bounds enclose its whole activity range over the column bounds (rule P2).
    case redundant
    /// A row one of whose bounds equals its extreme activity over the column bounds, so that it
    /// holds only with every column at the bound attaining it (rule P3).
    case forcing
}

/// One row appended by `InstanceGenerator.planted(_:rows:seed:kinds:)`.
public struct PlantedRow: Sendable, Equatable {
    /// The row's index in the planted problem.
    public let index: Int
    /// The structure the row was planted with.
    public let kind: PlantedRowKind
    /// For a duplicate, the row of the base instance it is a multiple of; `nil` otherwise.
    public let source: Int?
    /// For a duplicate, the factor λ: the planted row is λ times the source row; `nil` otherwise.
    public let factor: Double?
}

/// The structure of a planted column: exactly what one presolve rule of specification v0.2 §7.2 removes.
public enum PlantedColumnKind: String, Sendable, CaseIterable {
    /// A cost-free column with one entry: the slack of a row that became an equality (rule P5).
    case slack
    /// A free column with one entry, in a new equality row that defines it (rule P6).
    case freeSingleton
    /// A column that no row and no cost keeps off its lower bound (rule P4).
    case dominated
    /// A multiple of a column with the same multiple of its cost (rule P8, first case).
    case duplicateProportional
    /// A multiple of a column that costs more than that multiple (rule P8, second case).
    case duplicateDominated
    /// A column with one entry in a new equality row, like `.freeSingleton`, whose bounds
    /// are the range the row leaves it over the bounds of the row's other columns, widened
    /// by a margin ≥ 0: an implied free column (rule P6 as PRE-12 extends it). An end the
    /// row does not bound has no bound.
    case impliedFreeSingleton
    /// The same with one bound that cuts into that range: the row does not imply it, and
    /// rule P6 leaves the column.
    case boundedSingleton
    /// A continuous column with a cost and one or two entries in rows of the base, joined
    /// to a column of the base by a new equality row of the two (specification v0.2 §7.8,
    /// MPR-03.7): what the doubleton equations remove. Planted only when `kinds` names it,
    /// and in neither `allCases` nor `everyKind` (`plantable` has it).
    case doubleton

    /// The kinds of the default mix: the five of PRE-04, in their order, and not the two of
    /// PRE-12, which are planted only when `kinds` names them (`everyKind` has all seven).
    /// The generator draws kinds by the seed from the kinds it is given, so a default with
    /// more kinds would change every instance planted with the default, and tests of earlier
    /// groups pin those by seed.
    public static let allCases: [PlantedColumnKind] = [
        .slack, .freeSingleton, .dominated, .duplicateProportional, .duplicateDominated,
    ]

    /// Every kind: `allCases`, then `.impliedFreeSingleton` and `.boundedSingleton`. The
    /// order in which the generator filters the kinds it is given; the first five come
    /// first, so a list without the last two is drawn from as before.
    public static let everyKind: [PlantedColumnKind] = allCases + [.impliedFreeSingleton, .boundedSingleton]

    /// Every kind the generator can plant: `everyKind`, then `.doubleton` (MPR-03.7). The
    /// order in which the generator filters the kinds it is given. `.doubleton` comes last
    /// and is not in `everyKind`: a list without it is drawn from as before, and the tests
    /// of earlier groups that plant with `everyKind` and pin their instances by seed keep
    /// those instances.
    public static let plantable: [PlantedColumnKind] = everyKind + [.doubleton]
}

/// One column appended by `InstanceGenerator.planted(_:columns:seed:kinds:)`.
public struct PlantedColumn: Sendable, Equatable {
    /// The column's index in the planted problem.
    public let index: Int
    /// The structure the column was planted with.
    public let kind: PlantedColumnKind
    /// For a slack, the row it is the slack of; for a free singleton, an implied free
    /// singleton and a bounded singleton, the equality row that defines it; for a
    /// doubleton, the equality row that joins it to `source`; `nil` otherwise.
    public let row: Int?
    /// For a duplicate, the column it is a multiple of; for a doubleton, the column of the
    /// base its equation joins it to; `nil` otherwise.
    public let source: Int?
    /// For a duplicate, the factor λ: the planted column is λ times the source column; `nil` otherwise.
    public let factor: Double?
}

/// A constructed instance with planted structure appended. The known point, extended by the
/// value of every planted column, is still feasible and, with `dual`, still an optimal pair
/// with the same objective.
public struct PlantedInstance: Sendable {
    /// The planted problem.
    public let lp: CompiledLP
    /// An optimal primal solution: the base instance's, then the value of every planted column.
    /// The source of a proportional duplicate shares its value with the copy.
    public let primal: [Double]
    /// Optimal row duals, minimization form: the base instance's, then one per appended row.
    /// A planted row has the dual 0. The row a slack was planted on keeps its dual, which is
    /// also the slack's reduced cost. The row of a free singleton with the cost γ and the
    /// entry a has the dual γ/a, which makes the reduced cost of the singleton 0.
    public let dual: [Double]
    /// The optimal objective, in the model's own sense: the base instance's.
    public let objective: Double
    /// The seed of the last planting; the base instance's when nothing was planted.
    public let seed: UInt64
    /// The planted rows in ascending index order.
    public let plantedRows: [PlantedRow]
    /// The planted columns in ascending index order.
    public let plantedColumns: [PlantedColumn]

    /// The planted problem as a constructed instance, to plant further structure on it.
    public var constructed: ConstructedInstance {
        ConstructedInstance(lp: lp, primal: primal, dual: dual, objective: objective, seed: seed)
    }
}

/// A planted problem with one more piece appended that decides it: `InstanceGenerator.plantedInfeasible`,
/// `plantedUnbounded` and `plantedUnboundedBySlack` (specification v0.2 §7.5, PRE-18.1).
public struct CertificatePlant: Sendable {
    /// The problem: the base's, then the plant's columns and rows at the end.
    public let lp: CompiledLP
    /// The plant's columns in the order of its letters: a, b of the infeasible plant; u, v, w
    /// (u, v by slack) of the unbounded one. The seed chose which appended column has which letter.
    public let columns: [Int]
    /// The plant's rows in the order they are written in the plant's description. The seed
    /// chose which appended row is which.
    public let rows: [Int]
    /// The seed that placed the plant.
    public let seed: UInt64
}

/// The shapes of `InstanceGenerator.hilbert(order:form:integer:)`.
public enum HilbertForm: String, Sendable, CaseIterable {
    /// min cᵀx, H·x = b, x ≥ 0: one feasible point.
    case equality
    /// The same with free columns.
    case equalityFree
    /// min cᵀx, H·x ≥ b, x ≥ 0: every row active, every dual 1.
    case covering
    /// max cᵀx, H·x ≤ b, x ≥ 0.
    case packing
}

/// Options of the constructed-optimum generator.
public struct ConstructedOptions: Sendable {
    /// Fraction of stored entries per column, at least one entry per column and per row.
    public var density: Double = 0.2
    /// Make the optimal vertex primal degenerate: basic variables sitting on a bound.
    public var degenerate: Bool = false
    /// Include columns with no bounds.
    public var freeColumns: Bool = false
    /// Include rows bounded on both sides.
    public var rangeRows: Bool = false
    /// Emit a maximization model (the same problem, negated objective).
    public var maximize: Bool = false
    /// Spread the magnitudes of rows and columns over this many decades.
    public var scaleSpread: Double = 0

    public init() {}
}

public enum InstanceGenerator {
    /// Oracle 1: generate x*, y* with complementary slackness, derive the row bounds from Ax*
    /// and c = Aᵀy* + d. The optimum is then known exactly.
    ///
    /// In the minimization form with `d = c − Aᵀy`, optimality is: `d_j ≥ 0` for a column at
    /// its lower bound, `d_j ≤ 0` at its upper bound and `d_j = 0` strictly between; `y_i ≥ 0`
    /// for a row at its lower bound, `y_i ≤ 0` at its upper bound and `y_i = 0` strictly
    /// between (the dual of row i is the reduced cost of its logical column).
    public static func constructedOptimum(
        rows m: Int, columns n: Int, seed: UInt64, options: ConstructedOptions = .init()
    ) -> ConstructedInstance {
        var rng = SeededGenerator(seed: seed)

        // A: random sparse, every column and every row nonempty.
        var entries: [(row: Int, col: Int, value: Double)] = []
        var rowHasEntry = [Bool](repeating: false, count: m)
        func coefficient(_ rng: inout SeededGenerator) -> Double {
            let magnitude = rng.uniform(in: 0.5...4)
            return rng.chance(0.5) ? magnitude : -magnitude
        }
        for j in 0..<n {
            var any = false
            for i in 0..<m where rng.chance(options.density) {
                entries.append((i, j, coefficient(&rng)))
                rowHasEntry[i] = true
                any = true
            }
            if !any {
                let i = rng.integer(in: 0...(m - 1))
                entries.append((i, j, coefficient(&rng)))
                rowHasEntry[i] = true
            }
        }
        for i in 0..<m where !rowHasEntry[i] {
            entries.append((i, rng.integer(in: 0...(n - 1)), coefficient(&rng)))
        }
        if options.scaleSpread > 0 {
            let rowScale = (0..<m).map { _ in pow10(rng.uniform(in: -options.scaleSpread...options.scaleSpread)) }
            let colScale = (0..<n).map { _ in pow10(rng.uniform(in: -options.scaleSpread...options.scaleSpread)) }
            entries = entries.map { ($0.row, $0.col, $0.value * rowScale[$0.row] * colScale[$0.col]) }
        }
        let a = SparseCSC.fromTriplets(rows: m, cols: n, entries)

        // Columns: bounds, the optimal value and the sign of the reduced cost.
        var xl = [Double](repeating: 0, count: n)
        var xu = [Double](repeating: .infinity, count: n)
        var x = [Double](repeating: 0, count: n)
        var d = [Double](repeating: 0, count: n)
        for j in 0..<n {
            let kind = rng.uniform()
            if options.freeColumns && kind < 0.15 {
                // Free: any value, zero reduced cost.
                xl[j] = -.infinity
                xu[j] = .infinity
                x[j] = rng.uniform(in: -5...5)
                continue
            }
            let lower = rng.chance(0.7) ? 0 : rng.uniform(in: -4...4)
            let boxed = rng.chance(0.4)
            let upper = boxed ? lower + rng.uniform(in: 1...8) : Double.infinity
            xl[j] = lower
            xu[j] = upper
            let role = rng.uniform()
            if role < 0.45 {
                // Strictly inside (basic-like): zero reduced cost. A degenerate instance puts
                // some of these exactly on a bound, still with zero reduced cost.
                if options.degenerate && rng.chance(0.4) {
                    x[j] = lower
                } else {
                    x[j] = boxed ? lower + rng.uniform(in: 0.1...0.9) * (upper - lower) : lower + rng.uniform(in: 0.5...6)
                }
            } else if role < 0.8 || !boxed {
                x[j] = lower
                d[j] = rng.uniform(in: 0.2...3)
            } else {
                x[j] = upper
                d[j] = -rng.uniform(in: 0.2...3)
            }
        }

        // Rows: activity at x*, bounds around it and the sign of the dual.
        let activity = a.multiply(x)
        var rl = [Double](repeating: 0, count: m)
        var ru = [Double](repeating: 0, count: m)
        var y = [Double](repeating: 0, count: m)
        for i in 0..<m {
            let s = activity[i]
            let role = rng.uniform()
            let slack = rng.uniform(in: 0.5...5)
            let dual = rng.uniform(in: 0.2...3)
            let ranged = options.rangeRows && rng.chance(0.3)
            if role < 0.25 {
                // Equality: the dual has either sign.
                rl[i] = s
                ru[i] = s
                y[i] = rng.chance(0.5) ? dual : -dual
            } else if role < 0.5 {
                // Active at the lower bound: y ≥ 0.
                rl[i] = s
                ru[i] = ranged ? s + slack : .infinity
                y[i] = options.degenerate && rng.chance(0.3) ? 0 : dual
            } else if role < 0.75 {
                // Active at the upper bound: y ≤ 0.
                ru[i] = s
                rl[i] = ranged ? s - slack : -.infinity
                y[i] = options.degenerate && rng.chance(0.3) ? 0 : -dual
            } else {
                // Inactive: y = 0.
                if rng.chance(0.5) {
                    rl[i] = s - slack
                    ru[i] = ranged ? s + slack : .infinity
                } else {
                    ru[i] = s + slack
                    rl[i] = ranged ? s - slack : -.infinity
                }
            }
        }

        // c = Aᵀy + d makes (x, y) a primal-dual optimal pair.
        var c = a.multiplyTranspose(y)
        for j in 0..<n { c[j] += d[j] }
        var objective = 0.0
        for j in 0..<n { objective += c[j] * x[j] }

        let lp: CompiledLP
        if options.maximize {
            // The model "maximize −cᵀx" is stored as "minimize cᵀx"; its reported optimum is −cᵀx*.
            lp = CompiledLP(a: a, c: c, c0: 0, sense: .maximize, xl: xl, xu: xu, rl: rl, ru: ru)
            objective = -objective
        } else {
            lp = CompiledLP(a: a, c: c, c0: 0, sense: .minimize, xl: xl, xu: xu, rl: rl, ru: ru)
        }
        return ConstructedInstance(lp: lp, primal: x, dual: y, objective: objective, seed: seed)
    }

    /// The oracle-1 mix of §14.1: about 10% degenerate, 10% with free columns and 10% with
    /// range rows, sizes drawn between `minSize` and `maxSize`.
    public static func constructedSuite(
        count: Int, seed: UInt64, minSize: (rows: Int, columns: Int) = (5, 5),
        maxSize: (rows: Int, columns: Int) = (60, 120)
    ) -> [ConstructedInstance] {
        var rng = SeededGenerator(seed: seed)
        var result: [ConstructedInstance] = []
        result.reserveCapacity(count)
        for k in 0..<count {
            let m = rng.integer(in: minSize.rows...maxSize.rows)
            let n = rng.integer(in: Swift.max(minSize.columns, m / 2)...maxSize.columns)
            var options = ConstructedOptions()
            options.density = Swift.max(0.02, Swift.min(0.5, 6.0 / Double(m)))
            switch k % 10 {
            case 3: options.degenerate = true
            case 5: options.freeColumns = true
            case 7: options.rangeRows = true
            case 9: options.maximize = true
            default: break
            }
            result.append(constructedOptimum(rows: m, columns: n, seed: rng.next(), options: options))
        }
        return result
    }

    /// A random transportation problem: `sources × sinks` shipping columns, one supply row per
    /// source and one demand row per sink, total supply slightly above total demand so the
    /// problem is feasible and bounded.
    public static func transport(sources: Int, sinks: Int, seed: UInt64) -> CompiledLP {
        var rng = SeededGenerator(seed: seed)
        let n = sources * sinks
        let m = sources + sinks
        var entries: [(row: Int, col: Int, value: Double)] = []
        entries.reserveCapacity(2 * n)
        var c = [Double](repeating: 0, count: n)
        for s in 0..<sources {
            for t in 0..<sinks {
                let j = s * sinks + t
                entries.append((s, j, 1))
                entries.append((sources + t, j, 1))
                c[j] = (rng.uniform(in: 1...100)).rounded()
            }
        }
        let demand = (0..<sinks).map { _ in (rng.uniform(in: 5...50)).rounded() }
        let totalDemand = demand.reduce(0, +)
        var supply = (0..<sources).map { _ in rng.uniform(in: 1...2) }
        let weight = supply.reduce(0, +)
        supply = supply.map { ($0 / weight * totalDemand * 1.2).rounded(.up) }
        var rl = [Double](repeating: -.infinity, count: m)
        var ru = [Double](repeating: .infinity, count: m)
        for s in 0..<sources { ru[s] = supply[s] }
        for t in 0..<sinks { rl[sources + t] = demand[t] }
        return CompiledLP(
            a: SparseCSC.fromTriplets(rows: m, cols: n, entries), c: c,
            xl: [Double](repeating: 0, count: n), xu: [Double](repeating: .infinity, count: n), rl: rl, ru: ru)
    }

    /// An LP on the n × n Hilbert matrix H, h_ij = 1/(i + j − 1), whose only optimum is
    /// x = (1, …, 1), with the objective c = Hᵀ·1 and the right-hand side b = H·1.
    ///
    /// The Hilbert matrix is the textbook ill-conditioned matrix: its condition number grows
    /// like e^(3.5·n) — 1.5e7 at n = 6, 1.5e10 at n = 8, 1.6e13 at n = 10 — so these
    /// problems test what an engine does when feasibility and optimality within the usual
    /// tolerances no longer pin the solution down. Up to n = 8 a solve in double precision
    /// can recover x to about 1e-6; beyond that it cannot, and the most an engine can do is
    /// say so.
    public static func hilbert(order n: Int, form: HilbertForm, integer: Bool = false) -> ConstructedInstance {
        var entries: [(row: Int, col: Int, value: Double)] = []
        var b = [Double](repeating: 0, count: n)
        var c = [Double](repeating: 0, count: n)
        for i in 0..<n {
            for j in 0..<n {
                let value = 1 / Double(i + j + 1)
                entries.append((i, j, value))
                b[i] += value
                c[j] += value
            }
        }
        let a = SparseCSC.fromTriplets(rows: n, cols: n, entries)
        let zero = [Double](repeating: 0, count: n)
        let infinite = [Double](repeating: .infinity, count: n)
        let unbounded = [Double](repeating: -.infinity, count: n)
        let integerColumns: [Int32] = integer ? (0..<n).map { Int32($0) } : []
        let upper = integer ? [Double](repeating: 10, count: n) : infinite
        let lp: CompiledLP
        var dual = [Double](repeating: 1, count: n)
        switch form {
        case .equality:
            lp = CompiledLP(a: a, c: c, xl: zero, xu: upper, rl: b, ru: b, integerColumns: integerColumns)
        case .equalityFree:
            lp = CompiledLP(
                a: a, c: c, xl: integer ? zero : unbounded, xu: upper, rl: b, ru: b, integerColumns: integerColumns)
        case .covering:
            lp = CompiledLP(a: a, c: c, xl: zero, xu: upper, rl: b, ru: infinite, integerColumns: integerColumns)
        case .packing:
            // maximize cᵀx subject to H·x ≤ b: the minimization form has costs −c and duals −1.
            lp = CompiledLP(
                a: a, c: c.map { -$0 }, sense: .maximize, xl: zero, xu: upper, rl: unbounded, ru: b,
                integerColumns: integerColumns)
            dual = [Double](repeating: -1, count: n)
        }
        var objective = 0.0
        for value in b { objective += value }
        return ConstructedInstance(
            lp: lp, primal: [Double](repeating: 1, count: n), dual: dual, objective: objective, seed: UInt64(n))
    }

    /// A random bounded MILP: knapsack-style rows with nonnegative coefficients over integer
    /// columns in `[0, upper]`, optionally mixed with continuous columns. Maximization, always
    /// feasible (x = 0) and bounded.
    public static func randomMILP(
        rows m: Int, columns n: Int, seed: UInt64, integerFraction: Double = 1, upper: Int = 1,
        integralData: Bool = true
    ) -> CompiledLP {
        var rng = SeededGenerator(seed: seed)
        var entries: [(row: Int, col: Int, value: Double)] = []
        var rowSum = [Double](repeating: 0, count: m)
        for j in 0..<n {
            var any = false
            for i in 0..<m where rng.chance(0.5) {
                let v = integralData ? Double(rng.integer(in: 1...20)) : rng.uniform(in: 1...20)
                entries.append((i, j, v))
                rowSum[i] += v * Double(upper)
                any = true
            }
            if !any {
                let i = rng.integer(in: 0...(m - 1))
                let v = integralData ? Double(rng.integer(in: 1...20)) : rng.uniform(in: 1...20)
                entries.append((i, j, v))
                rowSum[i] += v * Double(upper)
            }
        }
        let profit = (0..<n).map { _ in integralData ? Double(rng.integer(in: 1...30)) : rng.uniform(in: 1...30) }
        var integerColumns: [Int32] = []
        for j in 0..<n where rng.uniform() < integerFraction { integerColumns.append(Int32(j)) }
        let ru = rowSum.map { integralData ? ($0 * 0.4).rounded(.down) : $0 * 0.4 }
        // Maximize profit: stored as minimize −profit.
        return CompiledLP(
            a: SparseCSC.fromTriplets(rows: m, cols: n, entries), c: profit.map { -$0 }, sense: .maximize,
            xl: [Double](repeating: 0, count: n), xu: [Double](repeating: Double(upper), count: n),
            rl: [Double](repeating: -.infinity, count: m), ru: ru, integerColumns: integerColumns)
    }

    private static func pow10(_ exponent: Double) -> Double {
        var result = 1.0
        let whole = Int(exponent.rounded(.towardZero))
        if whole >= 0 {
            for _ in 0..<whole { result *= 10 }
        } else {
            for _ in 0..<(-whole) { result /= 10 }
        }
        return result
    }
}

// MARK: - Planted rows (specification v0.2 §10, oracle "Planted structure")

extension InstanceGenerator {
    /// The factors λ of a planted duplicate row.
    private static let duplicateFactors: [Double] = [2, 0.5, 3, -7]

    /// The least distance, in units of the source row, that a loosened end of a planted
    /// duplicate keeps from the end of the row's activity range over the column bounds. It
    /// protects the pair for rule P7: an end outside that range, or on it, is redundant on its
    /// own, and rule P2 would relax it before the duplicate is looked for.
    private static let loosenedEndMargin = 0.25

    /// One planted row before it has an index.
    private struct RowPlant {
        var coefficients: [(col: Int, value: Double)]
        var lower: Double
        var upper: Double
        var source: Int?
        var factor: Double?
    }

    /// Appends `rows` rows to `base`, each with exactly the structure one presolve rule removes,
    /// none of which cuts the known point off: the known point stays optimal, with the dual 0 on
    /// every planted row. Everything is a function of `base` and `seed`. With `rows` 0 the
    /// result is `base`, whatever `kinds`, with its problem, names and seed; otherwise the
    /// problem is built anew, with default names.
    ///
    /// Only the kinds in `kinds` that `base` can carry are planted; it is a programming error
    /// to ask for a row when it can carry none of them. The seed mixes them: it draws the kinds
    /// without repetition while there are kinds left, so each occurs once when `rows` allows
    /// it, the other rows draw their kind freely, and the rows are appended in a seeded order.
    /// A row whose kind can no longer be planted at its turn (forcing rows use their columns
    /// up) draws another. `plantedRows` lists each row with its index and kind.
    ///
    /// - `.duplicate`: λ times a row of `base`, λ one of 2, 0.5, 3 and −7, with the source's
    ///   bounds times λ (ends swapped for −7). Each end is kept, moved outward by one unit in
    ///   the last place where the product rounded inward, so that the end divided by λ is never
    ///   tighter than the source's; or, one time in two and only where it then stays at least
    ///   0.25·|λ| inside the row's activity range over the column bounds, it is loosened. The
    ///   sources are distinct rows with at least two entries while such rows remain, so that a
    ///   planted row is proportional to its source alone; after that they repeat. A base
    ///   without a nonempty row cannot carry the kind.
    /// - `.redundant`: a row over up to four columns with both bounds finite (two or more when
    ///   the base has them), with the bounds `[L − δ, U + δ]`, L and U its minimum and maximum
    ///   activity over the column bounds, δ ≥ 0 and δ = 0 for one row in four. A base without
    ///   such a column cannot carry the kind.
    /// - `.forcing`: a row over up to four columns that are not fixed and sit exactly on a
    ///   bound in the known point (two or more when the base has them); no column is in two
    ///   forcing rows, so the kind runs out with those columns. One time in two the row
    ///   forces at its upper bound: the signs make those bounds attain the minimum activity L,
    ///   and the row is `(−∞, L]`. Otherwise it forces at its lower bound: they attain the
    ///   maximum activity U, and the row is `[U, +∞)`. The forcing side is the finite one.
    public static func planted(
        _ base: ConstructedInstance, rows: Int, seed: UInt64, kinds: [PlantedRowKind] = PlantedRowKind.allCases
    ) -> PlantedInstance {
        let lp = base.lp
        precondition(rows >= 0, "the number of rows to plant is negative")
        guard rows > 0 else {
            return PlantedInstance(
                lp: lp, primal: base.primal, dual: base.dual, objective: base.objective, seed: base.seed,
                plantedRows: [], plantedColumns: [])
        }
        var rng = SeededGenerator(seed: seed)
        let sources = duplicateSources(of: lp, using: &rng)
        let boxed = (0..<lp.n).filter { lp.xl[$0].isFinite && lp.xu[$0].isFinite }
        // The columns forcing rows may still use, taken from the end.
        var resting = (0..<lp.n).filter {
            lp.xl[$0] < lp.xu[$0] && (base.primal[$0] == lp.xl[$0] || base.primal[$0] == lp.xu[$0])
        }.shuffled(using: &rng)
        let forcingWidth = Swift.max(1, Swift.min(2, resting.count))
        func plantable(resting count: Int) -> [PlantedRowKind] {
            PlantedRowKind.allCases.filter { kind in
                guard kinds.contains(kind) else { return false }
                switch kind {
                case .duplicate: return !sources.isEmpty
                case .redundant: return !boxed.isEmpty
                case .forcing: return count >= forcingWidth
                }
            }
        }
        let sample = plantable(resting: resting.count).shuffled(using: &rng)
        precondition(!sample.isEmpty, "the base instance can carry none of the kinds asked for")
        var order = (0..<rows).map { k in
            k < sample.count ? sample[k] : sample[rng.integer(in: 0...(sample.count - 1))]
        }
        order.shuffle(using: &rng)

        var entries: [(row: Int, col: Int, value: Double)] = []
        entries.reserveCapacity(lp.nnz)
        for j in 0..<lp.n {
            for q in lp.a.range(ofColumn: j) { entries.append((Int(lp.a.rowIndex[q]), j, lp.a.values[q])) }
        }
        var rl = lp.rl
        var ru = lp.ru
        var planted: [PlantedRow] = []
        var duplicates = 0
        for k in 0..<rows {
            var kind = order[k]
            let possible = plantable(resting: resting.count)
            if !possible.contains(kind) {
                precondition(!possible.isEmpty, "the base instance can carry no further row of the kinds asked for")
                kind = possible[rng.integer(in: 0...(possible.count - 1))]
            }
            let plant: RowPlant
            switch kind {
            case .duplicate:
                plant = duplicateRow(of: lp, source: sources[duplicates % sources.count], using: &rng)
                duplicates += 1
            case .redundant:
                plant = redundantRow(of: lp, over: boxed, using: &rng)
            case .forcing:
                let count = rng.integer(in: forcingWidth...Swift.min(4, resting.count))
                plant = forcingRow(of: lp, at: base.primal, over: resting.suffix(count).sorted(), using: &rng)
                resting.removeLast(count)
            }
            let index = lp.m + k
            for entry in plant.coefficients { entries.append((index, entry.col, entry.value)) }
            rl.append(plant.lower)
            ru.append(plant.upper)
            planted.append(PlantedRow(index: index, kind: kind, source: plant.source, factor: plant.factor))
        }
        let problem = CompiledLP(
            a: SparseCSC.fromTriplets(rows: lp.m + rows, cols: lp.n, entries), c: lp.c, c0: lp.c0,
            sense: lp.sense, xl: lp.xl, xu: lp.xu, rl: rl, ru: ru, integerColumns: lp.integerColumns)
        return PlantedInstance(
            lp: problem, primal: base.primal, dual: base.dual + [Double](repeating: 0, count: rows),
            objective: base.objective, seed: seed, plantedRows: planted, plantedColumns: [])
    }

    /// The rows a duplicate is copied from, in a seeded order: those with at least two entries
    /// (two rows with one entry in the same column are already proportional), or those with one
    /// entry when there is none. An empty row is never a source.
    private static func duplicateSources(of lp: CompiledLP, using rng: inout SeededGenerator) -> [Int] {
        let wide = (0..<lp.m).filter { lp.aT.count(inColumn: $0) >= 2 }
        let narrow = (0..<lp.m).filter { lp.aT.count(inColumn: $0) == 1 }
        return (wide.isEmpty ? narrow : wide).shuffled(using: &rng)
    }

    /// λ times row `source`, with the bounds `λ·[rl, ru]` (ends swapped for λ < 0).
    ///
    /// An end that is kept is moved outward by one unit in the last place when the product
    /// rounded inward: the product is within half a unit of the true one, so the moved end is
    /// on the loose side of it, and its quotient by λ, which rounds monotonically, is never
    /// tighter than the source's end. One time in two an end is loosened instead, but only
    /// when it stays `loosenedEndMargin·|λ|` inside the row's activity range over the column
    /// bounds. An infinite end stays infinite.
    private static func duplicateRow(
        of lp: CompiledLP, source: Int, using rng: inout SeededGenerator
    ) -> RowPlant {
        let factor = duplicateFactors[rng.integer(in: 0...(duplicateFactors.count - 1))]
        var coefficients: [(col: Int, value: Double)] = []
        // The activity range of the planted row: an infinite column bound makes its side infinite.
        var minimum = 0.0
        var maximum = 0.0
        for q in lp.aT.range(ofColumn: source) {
            let j = Int(lp.aT.rowIndex[q])
            let value = factor * lp.aT.values[q]
            coefficients.append((j, value))
            minimum += value * (value > 0 ? lp.xl[j] : lp.xu[j])
            maximum += value * (value > 0 ? lp.xu[j] : lp.xl[j])
        }
        let lowerSource = factor > 0 ? lp.rl[source] : lp.ru[source]
        let upperSource = factor > 0 ? lp.ru[source] : lp.rl[source]
        var lower = factor * lowerSource
        var upper = factor * upperSource
        if factor > 0 ? lower / factor > lowerSource : lower / factor < lowerSource { lower = lower.nextDown }
        if factor > 0 ? upper / factor < upperSource : upper / factor > upperSource { upper = upper.nextUp }
        let margin = loosenedEndMargin * abs(factor)
        if rng.chance(0.5) {
            let loosened = lower - abs(factor) * rng.uniform(in: 0.5...3)
            if loosened >= minimum + margin { lower = loosened }
        }
        if rng.chance(0.5) {
            let loosened = upper + abs(factor) * rng.uniform(in: 0.5...3)
            if loosened <= maximum - margin { upper = loosened }
        }
        return RowPlant(coefficients: coefficients, lower: lower, upper: upper, source: source, factor: factor)
    }

    /// A row over up to four of the columns `boxed` (both bounds finite) with the bounds
    /// `[L − δ, U + δ]`: L and U are the row's minimum and maximum activity over the column
    /// bounds, summed in ascending column order; δ is 0 one time in four.
    private static func redundantRow(
        of lp: CompiledLP, over boxed: [Int], using rng: inout SeededGenerator
    ) -> RowPlant {
        let count = rng.integer(in: Swift.min(2, boxed.count)...Swift.min(4, boxed.count))
        var coefficients: [(col: Int, value: Double)] = []
        var minimum = 0.0
        var maximum = 0.0
        for j in boxed.shuffled(using: &rng).prefix(count).sorted() {
            let magnitude = rng.uniform(in: 0.5...4)
            let value = rng.chance(0.5) ? magnitude : -magnitude
            coefficients.append((j, value))
            minimum += value * (value > 0 ? lp.xl[j] : lp.xu[j])
            maximum += value * (value > 0 ? lp.xu[j] : lp.xl[j])
        }
        let slack = rng.chance(0.25) ? 0 : rng.uniform(in: 0.1...3)
        return RowPlant(coefficients: coefficients, lower: minimum - slack, upper: maximum + slack, source: nil, factor: nil)
    }

    /// A row over `columns` (ascending; not fixed, exactly on a bound at `x`) whose forcing
    /// side equals its extreme activity over the column bounds, summed in ascending column
    /// order, with `x` attaining it: `(−∞, L]` with a positive coefficient on a column at its
    /// lower bound and a negative one at its upper bound, or, one time in two, `[U, +∞)` with
    /// the signs reversed.
    private static func forcingRow(
        of lp: CompiledLP, at x: [Double], over columns: [Int], using rng: inout SeededGenerator
    ) -> RowPlant {
        let atUpper = rng.chance(0.5)
        var coefficients: [(col: Int, value: Double)] = []
        var extreme = 0.0
        for j in columns {
            let magnitude = rng.uniform(in: 0.5...4)
            let value = (x[j] == lp.xl[j]) == atUpper ? magnitude : -magnitude
            coefficients.append((j, value))
            extreme += value * x[j]
        }
        return RowPlant(
            coefficients: coefficients, lower: atUpper ? -.infinity : extreme,
            upper: atUpper ? extreme : .infinity, source: nil, factor: nil)
    }
}

// MARK: - Planted columns (specification v0.2 §10, oracle "Planted structure")

extension InstanceGenerator {
    /// The factors λ of a planted duplicate column: positive, as the bounds of the pair need.
    private static let columnFactors: [Double] = [2, 0.5, 3]

    /// The problem and its optimal pair while columns are planted, by rows and in the
    /// minimization form.
    private struct ColumnPlanting {
        /// The matrix by rows, each in ascending column order.
        var rows: [[(col: Int, value: Double)]]
        var c: [Double]
        var c0: Double
        var xl: [Double]
        var xu: [Double]
        var x: [Double]
        var rl: [Double]
        var ru: [Double]
        var y: [Double]
        /// Rows no planted column may enter: the planted rows and the sources of duplicate rows.
        var closed: [Bool]
        /// Rows that hold an entry of a planted dominated column: no slack is planted on them.
        var touched: [Bool]
        /// Columns that are not planted: a new row may use them and a duplicate may copy one.
        var original: [Bool]
        /// Per column, the duplicate planted from it: its index, its factor λ and what its
        /// cost has above λ times the source's (0 for a proportional duplicate).
        var copy: [(column: Int, factor: Double, surcharge: Double)?]
        /// The integer columns: rule P8 leaves them alone, so no duplicate copies one.
        var integer: [Bool]

        /// The kinds that still wait for their one column of the mix. Slacks and dominated
        /// columns compete for rows, the two duplicates for source columns: while a kind
        /// waits, the other leaves it one. With one row or one source between the two, the
        /// dominated column and the dominated duplicate have it.
        var owed: [PlantedColumnKind] = []

        /// The rows a slack can be planted on: with one finite bound at least (on a row free
        /// on both sides it would be a free column singleton, rule P6's), not an equality (it
        /// would be a fixed column, which another rule removes), not closed and not touched.
        private var openSlackRows: [Int] {
            rows.indices.filter {
                !closed[$0] && !touched[$0] && rl[$0] < ru[$0] && (rl[$0] > -.infinity || ru[$0] < .infinity)
            }
        }

        /// The rows a dominated column can enter: without a lower or without an upper bound,
        /// and not closed.
        private var openDominatedRows: [Int] {
            rows.indices.filter { !closed[$0] && (rl[$0] == -.infinity || ru[$0] == .infinity) }
        }

        /// The row left to a dominated column that is owed: one no slack could take, when
        /// there is one.
        private var rowKeptForDominated: Int? {
            guard owed.contains(.dominated) else { return nil }
            let open = openDominatedRows
            let slack = openSlackRows
            return open.last { !slack.contains($0) } ?? open.last
        }

        /// The row left to a slack that is owed: not the one left to a dominated column.
        private var rowKeptForSlack: Int? {
            guard owed.contains(.slack) else { return nil }
            let kept = rowKeptForDominated
            return openSlackRows.first { $0 != kept }
        }

        /// The rows the next slack may take.
        var slackRows: [Int] {
            let kept = rowKeptForDominated
            return openSlackRows.filter { $0 != kept }
        }

        /// The rows the next dominated column may enter.
        var dominatedRows: [Int] {
            let kept = rowKeptForSlack
            return openDominatedRows.filter { $0 != kept }
        }

        /// The columns the next duplicate may copy: `openSources` without the one left to
        /// the other duplicate kind while that one is owed.
        func duplicateSources(unbounded: Bool) -> [Int] {
            let forDominated = owed.contains(.duplicateDominated) ? openSources(unbounded: true).last : nil
            if !unbounded { return openSources(unbounded: false).filter { $0 != forDominated } }
            let forProportional = owed.contains(.duplicateProportional)
                ? openSources(unbounded: false).first { $0 != forDominated } : nil
            return openSources(unbounded: true).filter { $0 != forProportional }
        }

        /// The columns a duplicate can copy, so that the pair is rule P8's and no other rule's:
        /// - not planted, continuous, not fixed, in no closed row, and not copied yet;
        /// - with two entries at least: a column with one entry is proportional to every other
        ///   column with one entry in the same row, and may be a slack or a free singleton;
        /// - not what rule P4 fixes: lowering it can violate a row (a positive entry in a row
        ///   with a lower bound, a negative one in a row with an upper bound) or its cost is
        ///   negative, and raising it can violate a row or its cost is positive. Later plants
        ///   only add such rows.
        /// When `unbounded`, for a dominated duplicate: without an upper bound, and lowering it
        /// can violate a row whatever its cost, because the copy's cost is higher.
        private func openSources(unbounded: Bool) -> [Int] {
            let n = c.count
            var entries = [Int](repeating: 0, count: n)
            var inClosedRow = [Bool](repeating: false, count: n)
            var lockedDown = [Bool](repeating: false, count: n)
            var lockedUp = [Bool](repeating: false, count: n)
            for i in rows.indices {
                for entry in rows[i] {
                    entries[entry.col] += 1
                    if closed[i] { inClosedRow[entry.col] = true }
                    if entry.value > 0 ? rl[i] > -.infinity : ru[i] < .infinity { lockedDown[entry.col] = true }
                    if entry.value > 0 ? ru[i] < .infinity : rl[i] > -.infinity { lockedUp[entry.col] = true }
                }
            }
            return (0..<n).filter { j in
                guard original[j] && copy[j] == nil && !integer[j] && !inClosedRow[j] else { return false }
                guard xl[j] < xu[j] && entries[j] >= 2 && (lockedUp[j] || c[j] > 0) else { return false }
                return unbounded ? xu[j] == .infinity && lockedDown[j] : lockedDown[j] || c[j] < 0
            }
        }

        /// Whether a column of the kind can be planted now.
        func canPlant(_ kind: PlantedColumnKind) -> Bool {
            switch kind {
            case .slack: return !slackRows.isEmpty
            case .freeSingleton: return original.contains(true)
            case .dominated: return !dominatedRows.isEmpty
            case .duplicateProportional: return !duplicateSources(unbounded: false).isEmpty
            case .duplicateDominated: return !duplicateSources(unbounded: true).isEmpty
            case .impliedFreeSingleton: return original.contains(true)
            case .boundedSingleton: return !anchors.isEmpty
            case .doubleton: return !doubletonPartners.isEmpty && !doubletonRows.isEmpty
            }
        }

        /// Appends a column of the kind, which is then owed no longer. The kind is still owed
        /// while its rows or sources are chosen: they are the ones `canPlant` saw.
        mutating func plant(_ kind: PlantedColumnKind, using rng: inout SeededGenerator) -> PlantedColumn {
            precondition(canPlant(kind), "a column of a kind that cannot be planted")
            let column: PlantedColumn
            switch kind {
            case .slack: column = plantSlack(using: &rng)
            case .freeSingleton: column = plantFreeSingleton(using: &rng)
            case .dominated: column = plantDominated(using: &rng)
            case .duplicateProportional: column = plantProportionalDuplicate(using: &rng)
            case .duplicateDominated: column = plantDominatedDuplicate(using: &rng)
            case .impliedFreeSingleton: column = plantImpliedSingleton(cut: false, using: &rng)
            case .boundedSingleton: column = plantImpliedSingleton(cut: true, using: &rng)
            case .doubleton: column = plantDoubleton(using: &rng)
            }
            owed.removeAll { $0 == kind }
            return column
        }

        /// A row `rl ≤ aᵀx ≤ ru` becomes `aᵀx − s = 0` with the new cost-free column s in
        /// `[rl, ru]` at the row's activity. The row keeps its dual y, so s has the reduced
        /// cost y: the sign the row's active bound asked of y is the sign s's bound asks.
        private mutating func plantSlack(using rng: inout SeededGenerator) -> PlantedColumn {
            let candidates = slackRows
            let row = candidates[rng.integer(in: 0...(candidates.count - 1))]
            var activity = 0.0
            for entry in rows[row] { activity += entry.value * x[entry.col] }
            let column = c.count
            rows[row].append((column, -1))
            c.append(0)
            xl.append(rl[row])
            xu.append(ru[row])
            x.append(activity)
            appendPlantedColumn()
            rl[row] = 0
            ru[row] = 0
            return PlantedColumn(index: column, kind: .slack, row: row, source: nil, factor: nil)
        }

        /// A coefficient or a cost of either sign, away from zero.
        private static func signed(using rng: inout SeededGenerator) -> Double {
            let magnitude = rng.uniform(in: 0.5...4)
            return rng.chance(0.5) ? magnitude : -magnitude
        }

        /// A new equality row `wᵀx + a·t = b` over up to four columns that are not planted,
        /// with the new free column t of cost γ at a random value and b the row's activity
        /// there. Because `γ·t = γ·b/a − (γ/a)·wᵀx` on the row, the costs `c_k += γ·w_k/a` and
        /// the constant `c0 −= γ·b/a` (minimization form, like γ) leave the objective as it
        /// was. The row has the dual γ/a: t has the reduced cost 0, and no other reduced cost
        /// changes. A column that has a duplicate brings it into the row with λ times its
        /// entry, and the duplicate's cost follows its source's: the pair stays one.
        private mutating func plantFreeSingleton(using rng: inout SeededGenerator) -> PlantedColumn {
            let candidates = original.indices.filter { original[$0] }
            let count = rng.integer(in: Swift.min(2, candidates.count)...Swift.min(4, candidates.count))
            let a = Self.signed(using: &rng)
            let gamma = Self.signed(using: &rng)
            let value = rng.uniform(in: -5...5)
            var row: [(col: Int, value: Double)] = []
            var activity = 0.0
            for k in candidates.shuffled(using: &rng).prefix(count).sorted() {
                let w = Self.signed(using: &rng)
                row.append((k, w))
                c[k] += gamma * w / a
                guard let twin = copy[k] else { continue }
                row.append((twin.column, twin.factor * w))
                c[twin.column] = twin.factor * c[k] + twin.surcharge
            }
            row.sort { $0.col < $1.col }
            for entry in row { activity += entry.value * x[entry.col] }
            let column = c.count
            row.append((column, a))
            let b = activity + a * value
            c0 -= gamma * b / a
            rows.append(row)
            rl.append(b)
            ru.append(b)
            y.append(gamma / a)
            closed.append(false)
            touched.append(false)
            c.append(gamma)
            xl.append(-.infinity)
            xu.append(.infinity)
            x.append(value)
            appendPlantedColumn()
            return PlantedColumn(index: column, kind: .freeSingleton, row: rows.count - 1, source: nil, factor: nil)
        }

        /// How far a column must be from one of its finite bounds to give a bounded
        /// singleton's row room for a cut.
        private static let anchorReach = 0.1

        /// The distance of column k's known value from the further of its finite bounds; 0
        /// for a free column.
        private func reach(_ k: Int) -> Double {
            var reach = 0.0
            if xl[k] > -.infinity { reach = Swift.max(reach, x[k] - xl[k]) }
            if xu[k] < .infinity { reach = Swift.max(reach, xu[k] - x[k]) }
            return reach
        }

        /// The columns that give a bounded singleton's row room: not planted, and
        /// `anchorReach` or more from a finite bound.
        private var anchors: [Int] {
            original.indices.filter { original[$0] && reach($0) >= Self.anchorReach }
        }

        /// PRE-12.2. A free singleton's row, costs and dual (`plantFreeSingleton`: the new
        /// equality row `wᵀx + a·t = b`, the compensated costs, the dual γ/a, t at a random
        /// value), with bounds on t.
        ///
        /// The row leaves t the range `(b − wᵀx) / a` over the bounds of its other columns:
        /// with [L, U] the range of `wᵀx` there (each column at the bound its entry's sign
        /// asks for), `[(b − U)/a, (b − L)/a]` for a > 0 and `[(b − L)/a, (b − U)/a]` for
        /// a < 0. An end is finite only where every bound that enters it is.
        ///
        /// - The columns of the row are drawn among the columns that are not planted and have
        ///   a finite bound (all that are not planted when none has one), and the seed picks
        ///   one end of `wᵀx`, L or U, that the row is to bound: a column with one finite
        ///   bound gets the sign that brings that bound into the end, a column with two a
        ///   sign by the seed. So one end of t's range is finite, and the other where the
        ///   other bounds are finite too.
        /// - `.impliedFreeSingleton` (`cut` false): each finite end of the range, moved
        ///   outward by a margin, is the bound of t; the margin is 0 with probability 0.3 and
        ///   uniform in [0, 2] otherwise, drawn for each end. At an end the row does not
        ///   bound t has no bound.
        /// - `.boundedSingleton` (`cut` true): the same, and then one bound is moved into the
        ///   range. The row holds an anchor, a column `anchorReach` (0.1) or more from a
        ///   finite bound, with the sign that brings that bound into the end the row bounds
        ///   (a column with two finite bounds brings the further one), so the known value of
        ///   t is at least `0.5 · 0.1 / 4 = 0.0125` from that end of its range (entries are
        ///   0.5 to 4 in magnitude): the room. The end of t's range with the larger room is
        ///   cut by a share of the room uniform in [0.25, 0.75]: the bound is 0.003125 or
        ///   more inside the range and the known value 0.003125 or more inside the bound.
        ///
        /// The known point: t's value lies in its range because the other columns lie in
        /// their bounds, so it satisfies bounds at or beyond the range, and the cut leaves it
        /// strictly inside. Its reduced cost is 0 as a free singleton's is, which asks
        /// nothing of where t lies between its bounds, and a point that was optimal without
        /// the bounds and satisfies them is optimal with them.
        private mutating func plantImpliedSingleton(cut: Bool, using rng: inout SeededGenerator) -> PlantedColumn {
            let unplanted = original.indices.filter { original[$0] }
            let bounded = unplanted.filter { xl[$0] > -.infinity || xu[$0] < .infinity }
            let candidates = bounded.isEmpty ? unplanted : bounded
            let count = rng.integer(in: Swift.min(2, candidates.count)...Swift.min(4, candidates.count))
            let a = Self.signed(using: &rng)
            let gamma = Self.signed(using: &rng)
            let value = rng.uniform(in: -5...5)
            // The end of wᵀx the row is to bound: its minimum L, or its maximum U.
            let boundsMinimum = rng.chance(0.5)
            var chosen = Array(candidates.shuffled(using: &rng).prefix(count))
            if cut {
                let anchors = self.anchors
                let anchor = anchors[rng.integer(in: 0...(anchors.count - 1))]
                if !chosen.contains(anchor) { chosen[0] = anchor }
            }
            var row: [(col: Int, value: Double)] = []
            for k in chosen.sorted() {
                let magnitude = rng.uniform(in: 0.5...4)
                // A positive entry brings the lower bound into L and the upper one into U.
                let lowerFinite = xl[k] > -.infinity
                let upperFinite = xu[k] < .infinity
                let positive: Bool
                if lowerFinite && upperFinite {
                    let lowerIsFurther = x[k] - xl[k] >= xu[k] - x[k]
                    positive = cut ? lowerIsFurther == boundsMinimum : rng.chance(0.5)
                } else if lowerFinite || upperFinite {
                    positive = lowerFinite == boundsMinimum
                } else {
                    positive = rng.chance(0.5)
                }
                let w = positive ? magnitude : -magnitude
                row.append((k, w))
                c[k] += gamma * w / a
                guard let twin = copy[k] else { continue }
                row.append((twin.column, twin.factor * w))
                c[twin.column] = twin.factor * c[k] + twin.surcharge
            }
            row.sort { $0.col < $1.col }
            var activity = 0.0
            var least = 0.0
            var most = 0.0
            for entry in row {
                activity += entry.value * x[entry.col]
                least += entry.value * (entry.value > 0 ? xl[entry.col] : xu[entry.col])
                most += entry.value * (entry.value > 0 ? xu[entry.col] : xl[entry.col])
            }
            let column = c.count
            row.append((column, a))
            let b = activity + a * value
            c0 -= gamma * b / a
            // The range the row leaves t; an infinite end where a bound that enters it is.
            let impliedLower = a > 0 ? (b - most) / a : (b - least) / a
            let impliedUpper = a > 0 ? (b - least) / a : (b - most) / a
            var lower = impliedLower
            var upper = impliedUpper
            if lower > -.infinity && !rng.chance(0.3) { lower -= rng.uniform(in: 0...2) }
            if upper < .infinity && !rng.chance(0.3) { upper += rng.uniform(in: 0...2) }
            if cut {
                let roomBelow = value - impliedLower
                let roomAbove = impliedUpper - value
                let share = rng.uniform(in: 0.25...0.75)
                if impliedUpper < .infinity && (impliedLower == -.infinity || roomAbove >= roomBelow) {
                    upper = impliedUpper - share * roomAbove
                } else {
                    lower = impliedLower + share * roomBelow
                }
            }
            rows.append(row)
            rl.append(b)
            ru.append(b)
            y.append(gamma / a)
            closed.append(false)
            touched.append(false)
            c.append(gamma)
            xl.append(lower)
            xu.append(upper)
            x.append(value)
            appendPlantedColumn()
            return PlantedColumn(
                index: column, kind: cut ? .boundedSingleton : .impliedFreeSingleton, row: rows.count - 1,
                source: nil, factor: nil)
        }

        /// A new column at its lower bound 0 with a cost ≥ 0 and entries in up to three rows:
        /// positive where the row has no lower bound, negative where it has no upper bound, so
        /// lowering it violates no row. Its reduced cost `cost − Σ a_i·y_i` is ≥ 0, because
        /// such a row's dual has the sign opposite to the entry's. The cost is positive when
        /// the column has one entry: with the cost 0 it would be a slack.
        private mutating func plantDominated(using rng: inout SeededGenerator) -> PlantedColumn {
            let candidates = dominatedRows
            let count = rng.integer(in: 1...Swift.min(3, candidates.count))
            let column = c.count
            for row in candidates.shuffled(using: &rng).prefix(count) {
                let magnitude = rng.uniform(in: 0.5...4)
                let positive = rl[row] == -.infinity && (ru[row] < .infinity || rng.chance(0.5))
                rows[row].append((column, positive ? magnitude : -magnitude))
                touched[row] = true
            }
            c.append(count > 1 && rng.chance(0.25) ? 0 : rng.uniform(in: 0.2...3))
            xl.append(0)
            xu.append(rng.chance(0.5) ? .infinity : rng.uniform(in: 1...8))
            x.append(0)
            appendPlantedColumn()
            return PlantedColumn(index: column, kind: .dominated, row: nil, source: nil, factor: nil)
        }

        /// The columns a planted doubleton can be joined to: columns of the base, not fixed,
        /// and without a duplicate (the copy would have to stand in the equation with λ
        /// times the entry, as in a free singleton's row, and the equation would have
        /// three columns).
        private var doubletonPartners: [Int] {
            original.indices.filter { original[$0] && copy[$0] == nil && xl[$0] < xu[$0] }
        }

        /// The rows a planted doubleton's column can enter beside its equation: not closed,
        /// and holding columns of the base only. A row with a planted column keeps the
        /// structure that column was planted with (the bounds of an implied free singleton
        /// are the range its row leaves it; a slack's row is `= 0`), so each row of the
        /// base takes one such entry at most.
        private var doubletonRows: [Int] {
            rows.indices.filter { i in !closed[i] && !rows[i].isEmpty && rows[i].allSatisfy { original[$0.col] } }
        }

        /// A new equality row `a·t + w·x_k = b` that joins the new continuous column t, at a
        /// random value τ strictly inside its bounds (each bound infinite one time in
        /// four), to a column k of the base; t has the cost γ and an entry e_r in one or
        /// two rows of the base. What is compensated (minimization form, like γ):
        ///
        /// - the bounds of those rows move by `e_r·τ`, as their activity at the known point
        ///   does: each is as tight or as loose there as it was, and keeps its dual;
        /// - the equation has the dual `y = (γ − Σ e_r·y_r) / a`, which leaves t the reduced
        ///   cost 0;
        /// - `c_k += w·y`: the reduced cost of x_k is what it was;
        /// - `c0 −= w·y·x_k + γ·τ`: the objective at the known point is what it was.
        ///
        /// So the known pair, with τ and y appended, is an optimal pair of the new problem
        /// with the objective of the old one. The problem itself is a new one: a row t
        /// entered now depends on x_k through the equation. The equation is closed: no
        /// later plant enters it, and no duplicate copies x_k (the copy would make the
        /// equation one of three columns).
        private mutating func plantDoubleton(using rng: inout SeededGenerator) -> PlantedColumn {
            let partners = doubletonPartners
            let k = partners[rng.integer(in: 0...(partners.count - 1))]
            let candidates = doubletonRows
            let count = rng.integer(in: 1...Swift.min(2, candidates.count))
            let a = Self.signed(using: &rng)
            let w = Self.signed(using: &rng)
            let gamma = Self.signed(using: &rng)
            let value = rng.uniform(in: -5...5)
            let column = c.count
            var priced = 0.0
            for row in candidates.shuffled(using: &rng).prefix(count).sorted() {
                let e = Self.signed(using: &rng)
                rows[row].append((column, e))
                rl[row] += e * value
                ru[row] += e * value
                priced += e * y[row]
            }
            let dual = (gamma - priced) / a
            let b = a * value + w * x[k]
            rows.append([(k, w), (column, a)])
            rl.append(b)
            ru.append(b)
            y.append(dual)
            closed.append(true)
            touched.append(false)
            c[k] += w * dual
            c0 -= w * dual * x[k] + gamma * value
            c.append(gamma)
            xl.append(rng.chance(0.25) ? -.infinity : value - rng.uniform(in: 0.5...4))
            xu.append(rng.chance(0.25) ? .infinity : value + rng.uniform(in: 0.5...4))
            x.append(value)
            appendPlantedColumn()
            return PlantedColumn(index: column, kind: .doubleton, row: rows.count - 1, source: k, factor: nil)
        }

        /// The flags of a column that was just appended: planted, continuous, not copied.
        private mutating func appendPlantedColumn() {
            original.append(false)
            copy.append(nil)
            integer.append(false)
        }

        /// Appends the entries and the cost of column `source` times `factor`, the cost with
        /// `surcharge` on top, in every row that holds the source.
        private mutating func appendCopy(of source: Int, times factor: Double, surcharge: Double) {
            let column = c.count
            for i in rows.indices {
                if let entry = rows[i].first(where: { $0.col == source }) { rows[i].append((column, factor * entry.value)) }
            }
            c.append(factor * c[source] + surcharge)
            copy[source] = (column, factor, surcharge)
            appendPlantedColumn()
        }

        /// A copy k of a column j times λ > 0 with the cost `λ·c_j` and the bounds `[0, δ]`,
        /// while the upper bound of j goes down by `λ·δ`: `z = x_j + λ·x_k` keeps the range
        /// and the cost per unit that x_j had. The value of j is split so that z keeps it and
        /// the pair stays optimal with `d_k = λ·d_j`: j on its lower bound leaves k at 0, j on
        /// its upper bound puts k at δ and j on its new upper bound, and j strictly between its
        /// bounds (reduced cost 0) puts both strictly between theirs. The rows of j keep their
        /// activities up to the rounding of `x_j + λ·x_k`.
        private mutating func plantProportionalDuplicate(using rng: inout SeededGenerator) -> PlantedColumn {
            let candidates = duplicateSources(unbounded: false)
            let j = candidates[rng.integer(in: 0...(candidates.count - 1))]
            let factor = InstanceGenerator.columnFactors[rng.integer(in: 0...(InstanceGenerator.columnFactors.count - 1))]
            let column = c.count
            let width = xu[j] - xl[j]
            let delta = width.isFinite ? rng.uniform(in: 0.2...0.6) * width / factor : rng.uniform(in: 0.5...4)
            let value = x[j]
            let share: Double
            if value == xl[j] {
                share = 0
            } else if value == xu[j] {
                share = delta
                x[j] = xu[j] - factor * delta
            } else {
                let least = Swift.max(0, delta - (xu[j] - value) / factor)
                let most = Swift.min(delta, (value - xl[j]) / factor)
                share = least + rng.uniform(in: 0.25...0.75) * (most - least)
                x[j] = Swift.min(Swift.max(value - factor * share, xl[j]), xu[j] - factor * delta)
            }
            xu[j] -= factor * delta
            appendCopy(of: j, times: factor, surcharge: 0)
            xl.append(0)
            xu.append(delta)
            x.append(share)
            return PlantedColumn(index: column, kind: .duplicateProportional, row: nil, source: j, factor: factor)
        }

        /// A copy k of a column j without an upper bound times λ > 0, in `[0, δ]` at 0, with
        /// the cost `λ·c_j + γ`, γ > 0 (minimization form): a unit of `z = x_j + λ·x_k` is
        /// always cheaper through j, which can grow without limit. A column without an upper
        /// bound has a reduced cost `d_j ≥ 0` in an optimal pair, so `d_k = λ·d_j + γ > 0`,
        /// as a column at its lower bound needs. Column j keeps its bounds and its value.
        private mutating func plantDominatedDuplicate(using rng: inout SeededGenerator) -> PlantedColumn {
            let candidates = duplicateSources(unbounded: true)
            let j = candidates[rng.integer(in: 0...(candidates.count - 1))]
            let factor = InstanceGenerator.columnFactors[rng.integer(in: 0...(InstanceGenerator.columnFactors.count - 1))]
            let column = c.count
            appendCopy(of: j, times: factor, surcharge: rng.uniform(in: 0.2...3))
            xl.append(0)
            xu.append(rng.uniform(in: 0.5...4))
            x.append(0)
            return PlantedColumn(index: column, kind: .duplicateDominated, row: nil, source: j, factor: factor)
        }
    }

    /// Appends `columns` columns to `base`, each with exactly the structure one presolve rule
    /// removes and each with its value in the extended known point. The objective as a function
    /// of the old columns does not change, and `(primal, dual)` stays an optimal pair with the
    /// base's objective. Everything is a function of `base` and `seed`.
    ///
    /// Only the kinds in `kinds` that `base` can carry are planted, and planting never traps
    /// for want of room: when no kind can be planted any more the planting stops, and
    /// `plantedColumns` lists fewer than `columns` columns. A free singleton can always be
    /// planted, so with that kind among `kinds` the count is the one asked for. When nothing is
    /// planted (`columns` is 0, or no kind can be planted) the result is `base` itself, with its
    /// problem, names and seed; otherwise the problem is built anew, with default names.
    ///
    /// The seed mixes the kinds: it draws them without repetition while there are kinds left,
    /// the other columns draw their kind freely, and the columns are appended in a seeded
    /// order. So each kind that `base` can carry occurs once when `columns` allows it, with
    /// two exceptions, both decided the same way for every seed. Slacks and dominated columns
    /// compete for rows: a kind that waits for its one column is left a row by the other, and
    /// when there is one row for both, the dominated column has it and no slack is planted.
    /// The two duplicates compete for source columns in the same way, and with one source for
    /// both the dominated duplicate has it. A column whose kind cannot be planted at its turn
    /// draws another by the seed. `plantedColumns` lists each column with its index and kind.
    ///
    /// - `.slack`: a row `rl ≤ aᵀx ≤ ru` with `rl < ru` becomes `aᵀx − s = 0`, s a new
    ///   cost-free column in `[rl, ru]` (one end may be infinite) at the row's activity.
    ///   The row keeps its dual, which is also the reduced cost of s. Each row takes at most
    ///   one slack; an equality row takes none, and neither does a row free on both sides,
    ///   whose slack would be a free column singleton.
    /// - `.freeSingleton`: a new equality row `wᵀx + a·t = b` over up to four columns of
    ///   `base` that are not planted themselves, with the new free column t of cost γ ≠ 0;
    ///   the costs of those columns and the objective constant are compensated, so the
    ///   objective as a function of the old columns keeps its values on the row. The new row
    ///   has the dual γ/a. When one of its columns has a duplicate, the duplicate is in the
    ///   row too, with λ times the entry and the cost that keeps the pair what it was.
    /// - `.impliedFreeSingleton` and `.boundedSingleton` (PRE-12.2; only when `kinds` names
    ///   them, see `PlantedColumnKind.allCases`): a free singleton's row over columns of
    ///   `base` that have a finite bound, with bounds on the new column t. For the first
    ///   they are the range the row leaves t over the bounds of its other columns, each
    ///   finite end moved outward by a margin ≥ 0 (0 for three ends in ten), and no bound
    ///   at an end the row does not bound; for the second one bound lies 0.003125 or more
    ///   inside that range, and the known value as much inside the bound. A base without a
    ///   column 0.1 or more from a finite bound cannot carry the second.
    /// - `.dominated`: a new column in `[0, u]`, u finite or not, at 0, with a cost ≥ 0
    ///   (positive when it has one entry) and entries in up to three rows: positive in rows
    ///   without a lower bound, negative in rows without an upper bound. No slack is planted
    ///   on such a row afterwards, and a row with a slack takes no such entry. A base whose
    ///   rows all have two finite bounds cannot carry the kind.
    /// - `.duplicateProportional`: λ times a column j, λ one of 2, 0.5 and 3, with the cost
    ///   `λ·c_j` and the bounds `[0, δ]`; the upper bound of j goes down by `λ·δ`, and the
    ///   value of j is split between the two. The source is a continuous column of `base`,
    ///   not fixed, in no planted row, with two entries or more (so that no other column is
    ///   proportional to it), not one that rule P4 fixes (it has a row that keeps it from
    ///   going down or a negative cost, and a row that keeps it from going up or a positive
    ///   cost), and is copied once.
    /// - `.duplicateDominated`: λ times such a column j that has no upper bound and a row
    ///   that keeps it from going down, with the cost `λ·c_j + γ`, γ > 0 in the minimization
    ///   form, and the bounds `[0, δ]`, at 0. Column j is not changed.
    /// - `.doubleton` (MPR-03.7; only when `kinds` names it, see
    ///   `PlantedColumnKind.plantable`): a new equality row `a·t + w·x_k = b` of two
    ///   columns, the new continuous column t and a column k of `base` that is not fixed
    ///   and has no duplicate. t has a cost γ ≠ 0, a value strictly inside its bounds (each
    ///   infinite one time in four) and an entry in one or two rows of `base` that hold no
    ///   planted column; the bounds of those rows move with their activity, the cost of
    ///   x_k and the objective constant are compensated, and the equation has the dual
    ///   that leaves t the reduced cost 0. Its `PlantedColumn` names the equation as
    ///   `row` and k as `source`. A base without a row free of planted columns cannot
    ///   carry the kind.
    public static func planted(
        _ base: ConstructedInstance, columns: Int, seed: UInt64,
        kinds: [PlantedColumnKind] = PlantedColumnKind.allCases
    ) -> PlantedInstance {
        let unplanted = PlantedInstance(
            lp: base.lp, primal: base.primal, dual: base.dual, objective: base.objective, seed: base.seed,
            plantedRows: [], plantedColumns: [])
        return planted(unplanted, columns: columns, seed: seed, kinds: kinds)
    }

    /// The same on an instance that already has planted structure, which is kept: the lists
    /// of `base` are carried over, no column enters a planted row or the source of a planted
    /// duplicate row, and no new row uses a planted column, except that a free singleton's
    /// row takes the duplicate of a column it uses. Plant rows first, then columns.
    public static func planted(
        _ base: PlantedInstance, columns: Int, seed: UInt64,
        kinds: [PlantedColumnKind] = PlantedColumnKind.allCases
    ) -> PlantedInstance {
        let lp = base.lp
        precondition(columns >= 0, "the number of columns to plant is negative")
        guard columns > 0 else { return base }
        var rng = SeededGenerator(seed: seed)
        var work = ColumnPlanting(
            rows: (0..<lp.m).map { i in
                lp.aT.range(ofColumn: i).map { (col: Int(lp.aT.rowIndex[$0]), value: lp.aT.values[$0]) }
            },
            c: lp.c, c0: lp.c0, xl: lp.xl, xu: lp.xu, x: base.primal, rl: lp.rl, ru: lp.ru, y: base.dual,
            closed: [Bool](repeating: false, count: lp.m), touched: [Bool](repeating: false, count: lp.m),
            original: [Bool](repeating: true, count: lp.n), copy: [(column: Int, factor: Double, surcharge: Double)?](repeating: nil, count: lp.n),
            integer: lp.integerMask())
        for column in base.plantedColumns {
            work.original[column.index] = false
            if let source = column.source, let factor = column.factor {
                let surcharge = column.kind == .duplicateDominated ? lp.c[column.index] - factor * lp.c[source] : 0
                work.copy[source] = (column.index, factor, surcharge)
            }
            if column.kind == .doubleton, let row = column.row { work.closed[row] = true }
            guard column.kind == .dominated else { continue }
            for i in 0..<lp.m where work.rows[i].contains(where: { $0.col == column.index }) { work.touched[i] = true }
        }
        for row in base.plantedRows {
            work.closed[row.index] = true
            if let source = row.source { work.closed[source] = true }
        }
        var planted = base.plantedColumns
        let sample = PlantedColumnKind.plantable.filter { kinds.contains($0) && work.canPlant($0) }.shuffled(using: &rng)
        guard !sample.isEmpty else { return base }
        var order = (0..<columns).map { k in
            k < sample.count ? sample[k] : sample[rng.integer(in: 0...(sample.count - 1))]
        }
        order.shuffle(using: &rng)
        work.owed = Array(sample.prefix(columns))
        for planned in order {
            var kind = planned
            if !work.canPlant(kind) {
                let possible = PlantedColumnKind.plantable.filter { kinds.contains($0) && work.canPlant($0) }
                guard !possible.isEmpty else { break }
                kind = possible[rng.integer(in: 0...(possible.count - 1))]
            }
            planted.append(work.plant(kind, using: &rng))
        }
        guard planted.count > base.plantedColumns.count else { return base }
        var entries: [(row: Int, col: Int, value: Double)] = []
        for (i, row) in work.rows.enumerated() {
            for entry in row { entries.append((i, entry.col, entry.value)) }
        }
        let problem = CompiledLP(
            a: SparseCSC.fromTriplets(rows: work.rows.count, cols: work.c.count, entries), c: work.c,
            c0: work.c0, sense: lp.sense, xl: work.xl, xu: work.xu, rl: work.rl, ru: work.ru,
            integerColumns: lp.integerColumns)
        return PlantedInstance(
            lp: problem, primal: work.x, dual: work.y, objective: base.objective, seed: seed,
            plantedRows: base.plantedRows, plantedColumns: planted)
    }

    // MARK: - Planted certificates (specification v0.2 §7.5)

    /// The base of the certificate tests of PRE-18: a constructed optimum (8 to 16 rows, 20 to
    /// 32 columns; by `seed % 5` plain, degenerate, with free columns, with range rows,
    /// maximizing) with 5 to 10 planted columns of the default kinds, on which rules of the
    /// presolve beyond v0.1 fire. Everything is a function of `seed`.
    public static func certificateBase(_ seed: UInt64) -> PlantedInstance {
        var options = ConstructedOptions()
        options.degenerate = seed % 5 == 1
        options.freeColumns = seed % 5 == 2
        options.rangeRows = seed % 5 == 3
        options.maximize = seed % 5 == 4
        let base = constructedOptimum(
            rows: 8 + Int(seed % 9), columns: 20 + Int(seed % 13), seed: 7_000 + seed, options: options)
        return planted(base, columns: 5 + Int(seed % 6), seed: seed)
    }

    /// `base.lp` with `costs.count` new columns ≥ 0 and `rows.count` new rows appended, the
    /// plant of a certificate. Reads the base's matrix by rows and writes each new row over
    /// the new columns only, so the base and the plant share nothing but the objective.
    ///
    /// The seed places the plant and scales nothing: it draws which appended column has which
    /// letter and which appended row is which. `costs` is in the minimization form, one per
    /// letter, as `CompiledLP.c` stores it also for a base that maximizes. `rows` names the
    /// letters of each row.
    private static func certificatePlant(
        _ base: PlantedInstance, seed: UInt64, costs: [Double],
        rows: [(entries: [(letter: Int, value: Double)], lower: Double, upper: Double)]
    ) -> CertificatePlant {
        let lp = base.lp
        var rng = SeededGenerator(seed: seed)
        let columns = (lp.n..<(lp.n + costs.count)).shuffled(using: &rng)
        let places = (lp.m..<(lp.m + rows.count)).shuffled(using: &rng)
        var entries: [(row: Int, col: Int, value: Double)] = []
        for i in 0..<lp.m {
            for k in lp.aT.range(ofColumn: i) { entries.append((i, Int(lp.aT.rowIndex[k]), lp.aT.values[k])) }
        }
        var c = lp.c + [Double](repeating: 0, count: costs.count)
        for (letter, cost) in costs.enumerated() { c[columns[letter]] = cost }
        var rl = lp.rl + [Double](repeating: 0, count: rows.count)
        var ru = lp.ru + [Double](repeating: 0, count: rows.count)
        for (k, row) in rows.enumerated() {
            for entry in row.entries { entries.append((places[k], columns[entry.letter], entry.value)) }
            rl[places[k]] = row.lower
            ru[places[k]] = row.upper
        }
        let problem = CompiledLP(
            a: SparseCSC.fromTriplets(rows: lp.m + rows.count, cols: lp.n + costs.count, entries), c: c,
            c0: lp.c0, sense: lp.sense, xl: lp.xl + [Double](repeating: 0, count: costs.count),
            xu: lp.xu + [Double](repeating: .infinity, count: costs.count), rl: rl, ru: ru,
            integerColumns: lp.integerColumns)
        return CertificatePlant(lp: problem, columns: columns, rows: places, seed: seed)
    }

    /// `base` made infeasible: two new columns a, b ≥ 0 of cost 0 and the rows `a + b ≥ 3`
    /// and `a + 2·b ≤ 1` (the second gives `a + b ≤ 1`). The multipliers (1, −1) on the two
    /// rows are a proof. No rule of the presolve decides it (measured, PRE-18.1): an engine
    /// has to. The seed places the plant (see `CertificatePlant`) and scales nothing.
    public static func plantedInfeasible(_ base: PlantedInstance, seed: UInt64) -> CertificatePlant {
        certificatePlant(
            base, seed: seed, costs: [0, 0],
            rows: [
                (entries: [(letter: 0, value: 1), (letter: 1, value: 1)], lower: 3, upper: .infinity),
                (entries: [(letter: 0, value: 1), (letter: 1, value: 2)], lower: -.infinity, upper: 1),
            ])
    }

    /// `base` made unbounded in a way the presolve leaves to the engine: three new columns
    /// u, v, w ≥ 0, the cost −1 on u in the minimization form, and the rows `u − v ≤ 5`,
    /// `v − w ≤ 5`, `w − u ≤ 5`. The direction (1, 1, 1) on u, v, w keeps every row and
    /// improves forever. No column stands in one row alone, none is dominated and no two rows
    /// are multiples, so the rules take none of it (measured, PRE-18.1). The seed places the
    /// plant and scales nothing.
    public static func plantedUnbounded(_ base: PlantedInstance, seed: UInt64) -> CertificatePlant {
        certificatePlant(
            base, seed: seed, costs: [-1, 0, 0],
            rows: [
                (entries: [(letter: 0, value: 1), (letter: 1, value: -1)], lower: -.infinity, upper: 5),
                (entries: [(letter: 1, value: 1), (letter: 2, value: -1)], lower: -.infinity, upper: 5),
                (entries: [(letter: 2, value: 1), (letter: 0, value: -1)], lower: -.infinity, upper: 5),
            ])
    }

    /// `base` made unbounded as row PRE-18.1 of the specification writes it: two new columns
    /// u, v ≥ 0, the cost −1 on u in the minimization form, and the row `u − v ≤ 5`. This one
    /// the presolve decides itself: v stands in that row alone, the slack rule takes it and
    /// the row, and u is recorded as a column that improves forever (`Presolve.unboundedColumn`;
    /// measured, PRE-18.1). The engine then answers from that record and no reduced problem
    /// ends unbounded; `plantedUnbounded` is the plant that reaches the engine.
    public static func plantedUnboundedBySlack(_ base: PlantedInstance, seed: UInt64) -> CertificatePlant {
        certificatePlant(
            base, seed: seed, costs: [-1, 0],
            rows: [(entries: [(letter: 0, value: 1), (letter: 1, value: -1)], lower: -.infinity, upper: 5)])
    }
}
