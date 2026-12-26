import ZTronLPNumerics
@testable import ZTronLPCore
@testable import ZTronLPSimplex
@testable import ZTronLPTestSupport

enum ThinFallModels {
    static let inf = Double.infinity
    static let floor = Tolerances.default.dualFeasibility
    static let configurations: [(name: String, strategy: Simplex)] = [
        ("dual", Simplex(.dual)), ("primal", Simplex(.primal)), ("dual without presolve", Simplex(.dual, presolve: false)),
        ("primal without presolve", Simplex(.primal, presolve: false)),
    ]

    /// What holds the loop.
    enum End {
        /// Nothing: the objective falls for ever, by `fall` for each unit of the ray's largest entry.
        case none
        /// Its last column ends far out.
        case farBound
        /// A row that has no room at the vertex: the loop rests at 0.
        case rowAtTheVertex
        /// Nothing, and its costs are typed so that they cancel: what is left is the rounding of the last one.
        case roundingOfTheCosts
    }

    /// The healthy LP is `ReviewDEF01Group.healthy`, its rows and columns over 0, 4, 6 or 8 decades. The loop's rows are
    /// r_{i+1}·z_i − r_i·z_{i+1} = 0, and up to four rows of the healthy part have entries of two of its columns that
    /// cancel along r. With `end == .none` the ray is (0, r), exactly, and in a third of the models one row of the loop is
    /// left out, so that some fall by far more along a part of it.
    static func model(_ s: Int, _ end: End) -> (lp: CompiledLP, ray: [Double], fall: Double) {
        var g = SeededGenerator(seed: 8_800_000 + UInt64(s))
        func pick(_ a: Int, _ b: Int) -> Int { Int.random(in: a...b, using: &g) }
        let lp = healthy(25 * s + [0, 10, 15, 20][s % 4] + (s / 4) % 5).lp.relaxed()
        let k = pick(2, 5)
        var r = [Double](repeating: 1, count: k)
        if s % 3 == 0 { for i in 0..<k { r[i] = i == k - 1 ? [1.0, 2, 4][pick(0, 2)] : Double(pick(1, 4)) } }
        let largest = r.max() ?? 1
        var entries: [(row: Int, col: Int, value: Double)] = []
        for j in 0..<lp.n {
            for p in lp.a.colStart[j]..<lp.a.colStart[j + 1] {
                entries.append((row: Int(lp.a.rowIndex[p]), col: j, value: lp.a.values[p]))
            }
        }
        var (rl, ru) = (lp.rl, lp.ru)
        for i in 0..<((end == .none && k > 2 && s % 3 == 1) ? k - 2 : k - 1) {
            entries.append((row: rl.count, col: lp.n + i, value: r[i + 1]))
            entries.append((row: rl.count, col: lp.n + i + 1, value: -r[i]))
            rl.append(0)
            ru.append(0)
        }
        var used = Set<Int>()
        for _ in 0..<pick(0, 4) {
            let (i, p, q) = (pick(0, lp.m - 1), pick(0, k - 1), pick(0, k - 1))
            let a = Double(pick(1, 8)) * [1.0, 0x1p10, 0x1p-10, 0x1p20][pick(0, 3)]
            guard p != q, used.insert(i).inserted else { continue }
            entries.append((row: i, col: lp.n + p, value: a * r[q]))
            entries.append((row: i, col: lp.n + q, value: -a * r[p]))
        }
        let size = [4.0, 19.5, 64, 1000][pick(0, 3)]
        var fall = (1 + Double(pick(0, 7)) / 8) * [0x1p-18, 0x1p-20, 0x1p-22, 0x1p-23, 0x1p-24, 0x1p-26, 0x1p-29, 0x1p-34][pick(0, 7)]
        var (c, left) = ([Double](repeating: 0, count: k), 0.0)
        for i in 0..<(k - 1) {
            // In 64ths the costs and their sum are exact; in tenths neither is.
            c[i] = end == .roundingOfTheCosts ? Double(pick(-99, 99)) / 10 : Double(pick(-64, 64)) / 64 * size
            left -= c[i] * r[i]
        }
        if end == .roundingOfTheCosts { fall = 0 }
        c[k - 1] = (left - fall * largest) / r[k - 1]
        var xu = lp.xu + r.map { _ in inf }
        switch end {
        case .none, .roundingOfTheCosts: break
        case .farBound: xu[lp.n + k - 1] = [1.0, 0x1p10, 0x1p20][s % 3]
        case .rowAtTheVertex:
            entries.append((row: rl.count, col: lp.n, value: 1))
            entries.append((row: rl.count, col: lp.n + k - 1, value: 1))
            rl.append(-inf)
            ru.append(0)
        }
        let model = CompiledLP(
            a: SparseCSC.fromTriplets(rows: rl.count, cols: lp.n + k, entries), c: lp.c + c, c0: lp.c0, sense: lp.sense,
            xl: lp.xl + r.map { _ in 0 }, xu: xu, rl: rl, ru: ru)
        return (model, [Double](repeating: 0, count: lp.n) + r, fall)
    }

    /// The reduced costs of an answer in the minimization form.
    static func reducedCosts(_ answer: SimplexAnalysis, on lp: CompiledLP) -> [Double] {
        (answer.reducedCosts ?? []).map { lp.sense == .maximize ? -$0 : $0 }
    }

    /// Whether `answer` is "unbounded" with all that proves it: a point that the checker accepts, and a ray that holds
    /// with no tolerance.
    static func isProvedUnbounded(_ answer: SimplexAnalysis, on lp: CompiledLP) -> Bool {
        guard answer.status == .unbounded, let point = answer.primal, let ray = answer.primalRay else { return false }
        return Simplex.missByTheCheck(point, on: lp) <= 1 && lp.wholeRay(near: ray) != nil
            && answer.objectiveValue == nil && answer.bound == nil
    }
}

