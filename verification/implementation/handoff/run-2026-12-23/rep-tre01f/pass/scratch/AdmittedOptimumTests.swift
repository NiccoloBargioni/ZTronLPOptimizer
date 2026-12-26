import Foundation
import Testing
import ZTronLPCore
import ZTronLPSimplex
import ZTronLPTestSupport
@testable import ZTronLPBranchAndBound

// The repair of finding F1 of the closing review of group TRE-01 (specification v0.2 §13.17, item 75):
// `.optimal` is the optimum among the points that the rule for incumbents takes on the problem as
// given. The finding's own tests are in `ReviewTRE01GroupTests.swift`; here are the family it came
// from, whole, with the optimum of every model, the models that must not notice, and the parts.

/// Python's `random.Random(seed)`, as far as the generator of the review's healthy families asks it:
/// the Mersenne Twister MT19937, seeded by an array of one word.
private struct PythonRandom {
    private var state = [UInt32](repeating: 0, count: 624)
    private var next = 624

    init(_ seed: UInt32) {
        state[0] = 19_650_218
        for i in 1..<624 { state[i] = 1_812_433_253 &* (state[i - 1] ^ (state[i - 1] >> 30)) &+ UInt32(i) }
        var i = 1
        func step() {
            i += 1
            if i == 624 { (state[0], i) = (state[623], 1) }
        }
        for _ in 0..<624 {
            state[i] = (state[i] ^ ((state[i - 1] ^ (state[i - 1] >> 30)) &* 1_664_525)) &+ seed
            step()
        }
        for _ in 0..<623 {
            state[i] = (state[i] ^ ((state[i - 1] ^ (state[i - 1] >> 30)) &* 1_566_083_941)) &- UInt32(i)
            step()
        }
        state[0] = 0x8000_0000
    }

    private mutating func word() -> UInt32 {
        if next == 624 {
            for k in 0..<624 {
                let y = (state[k] & 0x8000_0000) | (state[(k + 1) % 624] & 0x7FFF_FFFF)
                state[k] = state[(k + 397) % 624] ^ (y >> 1) ^ (y & 1 == 0 ? 0 : 0x9908_B0DF)
            }
            next = 0
        }
        var y = state[next]
        next += 1
        y ^= y >> 11
        y ^= (y << 7) & 0x9D2C_5680
        y ^= (y << 15) & 0xEFC6_0000
        return y ^ (y >> 18)
    }

    /// `random()`: 53 bits.
    mutating func unit() -> Double {
        let a = word() >> 5, b = word() >> 6
        return (Double(a) * 67_108_864 + Double(b)) * (1 / 9_007_199_254_740_992)
    }

    private mutating func below(_ n: Int) -> Int {
        let bits = Int.bitWidth - n.leadingZeroBitCount
        while true {
            let r = Int(word() >> UInt32(32 - bits))
            if r < n { return r }
        }
    }

    /// `randint(a, b)`.
    mutating func integer(_ a: Int, _ b: Int) -> Int { a + below(b - a + 1) }
    /// `choice(items)`.
    mutating func choice<Item>(_ items: [Item]) -> Item { items[below(items.count)] }
    /// `uniform(a, b)`.
    mutating func uniform(_ a: Double, _ b: Double) -> Double { a + (b - a) * unit() }
}

/// The 1,300 models of the review on which nothing sits on the edge of a tolerance: 700 of the
/// package's own generator and 600 of the review's (`gen.py`, here in Swift, the same numbers in the
/// same order).
private enum HealthyModels {
    struct Model {
        var c: [Double] = [], l: [Double] = [], u: [Double] = [], integers: [Int32] = []
        var rows: [(lower: Double, upper: Double, entries: [(Int, Double)])] = []

        var lp: CompiledLP {
            var triplets: [(row: Int, col: Int, value: Double)] = []
            for (i, row) in rows.enumerated() { triplets += row.entries.map { (i, $0.0, $0.1) } }
            return CompiledLP(
                a: SparseCSC.fromTriplets(rows: rows.count, cols: c.count, triplets), c: c, xl: l, xu: u,
                rl: rows.map(\.lower), ru: rows.map(\.upper), integerColumns: integers)
        }
    }

    /// `n` columns, each an integer one with the chance `share`, and a point inside their bounds.
    private static func columns(_ rng: inout PythonRandom, _ n: Int, _ share: Double) -> (Model, [Double]) {
        var model = Model(), point: [Double] = []
        for j in 0..<n {
            let isInteger = rng.unit() < share
            let low = rng.integer(-2, 1), high = low + rng.integer(1, 3)
            if isInteger {
                model.integers.append(Int32(j))
                point.append(Double(rng.integer(low, high)))
            } else {
                point.append(rng.uniform(Double(low), Double(high)))
            }
            model.l.append(Double(low))
            model.u.append(Double(high))
        }
        return (model, point)
    }

    /// The two sides of a row around the activity of `point`, of a kind drawn from `kinds`.
    private static func sides(
        _ rng: inout PythonRandom, _ entries: [(Int, Double)], _ point: [Double], _ kinds: [String]
    ) -> (Double, Double) {
        let activity = entries.reduce(0) { $0 + $1.1 * point[$1.0] }
        switch rng.choice(kinds) {
        case "eq": return (activity, activity)
        case "le": return (-.infinity, activity + Double(rng.choice([0, 0, 1])) * rng.unit() * 3)
        case "ge": return (activity - Double(rng.choice([0, 0, 1])) * rng.unit() * 3, .infinity)
        default:
            let lower = activity - rng.unit() * 3 * 3
            return (lower, activity + rng.unit() * 3 * 3)
        }
    }

    /// Integer columns alone, whole data, small boxes.
    static func pure(_ seed: Int) -> Model {
        var rng = PythonRandom(UInt32(600_000 + seed))
        let n = rng.integer(5, 9), m = rng.integer(3, 6)
        let (box, point) = columns(&rng, n, 1)
        var model = box
        for _ in 0..<m {
            var entries: [(Int, Double)] = []
            for j in 0..<n where rng.unit() < 0.6 {
                let sign = rng.choice([-1, 1])
                entries.append((j, Double(sign * rng.integer(1, 9))))
            }
            if entries.isEmpty { entries = [(0, 1)] }
            let (lower, upper) = sides(&rng, entries, point, ["eq", "le", "ge", "range", "le", "ge"])
            model.rows.append((lower.rounded(.toNearestOrEven) + 0, upper.rounded(.toNearestOrEven) + 0, entries))
        }
        for _ in 0..<n { model.c.append(Double(rng.integer(-9, 9))) }
        return model
    }

    /// Mixed, with equality rows, ordinary data.
    static func mixed(_ seed: Int) -> Model {
        var rng = PythonRandom(UInt32(700_000 + seed))
        let n = rng.integer(7, 11), m = rng.integer(3, 6)
        let (box, point) = columns(&rng, n, 0.6)
        var model = box
        for _ in 0..<m {
            var entries: [(Int, Double)] = []
            for j in 0..<n where rng.unit() < 0.6 {
                let sign = rng.choice([-1, 1]), whole = sign * rng.integer(1, 9)
                entries.append((j, Double(whole) * rng.uniform(0.7, 1.3)))
            }
            if entries.isEmpty { entries = [(0, 1)] }
            let (lower, upper) = sides(&rng, entries, point, ["eq", "eq", "le", "ge"])
            model.rows.append((lower, upper, entries))
        }
        for _ in 0..<n { model.c.append(Double(rng.integer(-9, 9))) }
        return model
    }

    /// One of the two above with rows that contradict each other by 0.3 to 0.5 on a sum of integer
    /// columns.
    static func infeasible(_ seed: Int) -> Model {
        var rng = PythonRandom(UInt32(800_000 + seed))
        var model = seed % 2 == 1 ? pure(seed + 50_000) : mixed(seed + 50_000)
        var entries: [(Int, Double)] = []
        for j in model.integers.map(Int.init) where rng.unit() < 0.7 {
            let sign = rng.choice([-1, 1])
            entries.append((j, Double(sign * rng.integer(1, 5))))
        }
        if entries.isEmpty { entries = [(Int(model.integers[0]), 1)] }
        let t = Double(rng.integer(-3, 3)), margin = rng.choice([0.3, 0.5, 0.5])
        if rng.unit() < 0.5 {
            model.rows.append((t + margin, t + margin, entries))
        } else {
            model.rows.append((t + margin / 2, .infinity, entries))
            model.rows.append((-.infinity, t + 1 - margin / 2, entries))
        }
        return model
    }

    static let all: [(name: String, lp: CompiledLP)] = {
        var found: [(String, CompiledLP)] = []
        for seed in 1...300 {
            found.append(("small-\(seed)", InstanceGenerator.randomMILP(rows: 6, columns: 16, seed: UInt64(seed), upper: 2)))
        }
        for seed in 1...400 {
            let lp = InstanceGenerator.randomMILP(
                rows: 6, columns: 18, seed: UInt64(seed), integerFraction: 0.6, upper: 3, integralData: false)
            found.append(("mixed-\(seed)", lp))
        }
        for seed in 1...200 { found.append(("pureint-\(seed)", pure(seed).lp)) }
        for seed in 1...200 { found.append(("eqmixed-\(seed)", mixed(seed).lp)) }
        for seed in 1...200 { found.append(("infeas-\(seed)", infeasible(seed).lp)) }
        return found
    }()
}

private enum AdmittedOptimum {
    /// Whether two objectives are the same by the default gap.
    static func agree(_ a: Double, _ b: Double) -> Bool {
        abs(a - b) <= ReviewTRE01Group.gap * max(1, abs(a), abs(b))
    }

    struct Answer: Sendable {
        let name: String
        let method: String
        let status: SolveStatus
        let objective: Double?
    }

    /// The answers of the deterministic default search to `models`, with the primal and with the dual
    /// simplex in its nodes, six models at a time, in the order of `models`.
    static func answers(to models: [(name: String, lp: CompiledLP)]) async throws -> [Answer] {
        try await withThrowingTaskGroup(of: (Int, [Answer]).self) { group in
            var found = [[Answer]](repeating: [], count: models.count), next = 0
            func start() {
                guard next < models.count else { return }
                let k = next, (name, lp) = models[k]
                next += 1
                group.addTask {
                    var pair: [Answer] = []
                    for (word, method) in [("primal", Simplex.Method.primal), ("dual", .dual)] {
                        let a = try await ReviewTRE01Group.search(method).solve(lp, context: SolveContext())
                        pair.append(Answer(name: name, method: word, status: a.status, objective: a.objectiveValue))
                    }
                    return (k, pair)
                }
            }
            for _ in 0..<6 { start() }
            while let (k, pair) = try await group.next() {
                found[k] = pair
                start()
            }
            return found.flatMap { $0 }
        }
    }

    /// The planted mixed family of the step-3 review, seeds 1 to 1000, solved once for the tests that
    /// ask for it.
    static let planted = Task { try await answers(to: (UInt64(1)...1000).map { ("\($0)", ReviewTRE01Group.planted($0)) }) }

    /// The optimum of seeds 1 to 1000 among the points that the rule takes: HiGHS 1.16.1 at tolerances
    /// of 1e-9 and an exact gap, on the model with every side moved out by 1e-7 of its row's unit and
    /// every bound by 1e-7 (`ownrule.py` of the repair passes). "-" is infeasible, "?" no answer.
    static let reference: [Double?] = table.split(whereSeparator: \.isWhitespace).map { Double($0) }

    private static let table = """
        -9.4091072 28.334515 -23.203919 -23.670055 -49.057689 -7.8252526 5.9939957 29.000001 11.97465 -55.586825 4.754538 -61.668694
        32.286131 -6.9011313 9.6576642 12.42345 30.478499 -67.753386 5.1754042 -4.565039 -5.4140767 -8.6543946 -11.403731 -8.0000027
        19 -18 12.861048 14.517937 23.200026 8.0000003 -18.737585 -29.951394 1.1696879 -1.1296992 -65.846488 -25.775668 -15.550442
        5.0000004 -26.222574 -12.053199 -40.396669 9.5253384 9.5710554 -35.000002 -29.961414 14.225828 10.755974 7.0000013 -2.0055818
        -8.4402343 2.0793335 12 -1.2627439 -14 10.782406 -0.064295244 - 2.5733078 -20.594082 -16 -31.208964 1.4687036 4.9999999
        -7.9999997 -41.466047 10.01789 -36.119242 -3.6528343 -31.650722 3.000001 -50.205876 -42.800045 -24.011268 6.9999997 -24.882411
        -45.699651 1.9999993 15.716498 -30.776655 23.858484 28 8.8958178 -18.267237 -24.361438 -16.701237 -6.8610427 -0.069949998
        19.999999 42.04308 31.614862 7.7319526 2.4546576 17.346461 8.2920317 ? -37 -8.0608888 -16.152611 8.4801833 3.4849078 8.0000002
        9.5784638 -8.999462 23.57304 -56.027535 14.096268 10.225751 -1.8074924 11.878784 30.303788 -1.174152 -4.7733581 -15.768113 -9
        -37.000001 26.001623 17.241603 -1.7207753 -26.107035 33.799113 -8.0000007 -29.208253 -13.531022 14.656085 9.0000001 -21.316816
        29.644176 18.981214 -50.172253 -80.000002 -10.212308 11.028342 -6.9946084 -26.450719 -37 -43.963087 -10.195071 9.7651042
        1.9775448 2.666983 1.9999994 -6.7699473 -15.239347 -7.576288 -29.915464 23 -22.000001 -28.752907 0.55838487 5.6224353
        11.227809 -41.060359 -3.0527034 23.213084 -0.29880626 -13.508115 ? 2.902737 -23.532996 -24.622889 8.980715 -31.676104
        1.9942896 30.167653 14 -19.28372 -0.24054559 -66.453059 -23.149361 3.7362337 -19.501264 5.179095 -51.302351 5.2291153
        -1.6821557 -7.0000001 28.865914 16.890672 -8.6651945 5.9999998 36 10.999999 -9.3241853 21.855767 -12 -19.272535 -8.4021388
        -16.157803 11.877625 0.6009791 -2.9999999 -26.37337 33.603911 -5.516402 -37.000002 -27.230601 4.0000004 -38.000001 20.114024
        -42.000001 -30.000001 - -38.790389 -1.0000006 -5.4747858 -35.463459 -35.427814 -54.567989 8.9999996 -22.311711 -0.57256861
        -2.5520685 -33.075152 39.170958 17.506298 19.746564 -13.337421 -3 5.794934 -16.021059 3.0000002 -26.149063 28.036883 3.1425849
        -66.420772 -20.000003 -41.906586 48.000001 2.9999986 -19.469166 -10.611096 -3.4620569 19.016887 8.9000422 -7.0000008 9.0000009
        -15.404871 -6.6469475 -16.460275 0.51518331 -13.000002 10.83485 -25.219251 13.940573 -17.647471 6.7458042 25.863101 30.921057
        -13.000001 -24.757905 -55.844452 -29.442033 -40.180046 31.519739 -35.599843 -17.931028 7.4402905 2.6141131 6.3267954 -41.20017
        -36.312322 -17.64879 -14.012295 4.0392297 -5.0095466 18.999999 24.105265 5.5114001 -15.434897 -5.9205578 16.415627 6.081702
        -15.236591 -10.330125 -3.056248 3.9388059 -36.269168 -9.2494015 6.3946753 -27.000002 -16.216368 21.149585 -26.000001 -6.229944
        -7.7246243 24.237354 6.2776372 -3.9688274 21.549638 28.416319 -47.451957 18.796511 33.427422 -17.020588 15 -0.97179924
        -48.02756 -34.000004 -38.000001 7.6843775 -7.754123e-07 12 38.144122 -42.899807 -55.00183 -37.289719 7.6057653 6.8775524
        -2.3132161 19.297212 12.631563 -75.509069 -40.104539 15.999997 -22.320921 6.4719056 -8.8352672 -18.000001 33.588185 -10.442161
        -42.685226 -18.19297 -40.283287 15.167087 30.352996 -10.396154 - -21.226666 6.9999994 -5.9142486 20.837416 -21.467178
        -5.0591314 15.205683 -0.93201311 4.7508277 51.929181 -12.134028 -34.930018 23.62655 -19.314246 -14.979638 -38.634685
        -4.8520695 - -15.346248 -19.142861 42.260131 18.182006 -68.249086 -48.199893 -28.195227 25.000001 -15.307042 -32.513931
        -32.310481 1.746407 0.67321941 3.3457677 -16 -34.778452 -19.52045 1.9962851 -12.414765 3.5967021 -17.247152 2.0941494
        7.943982e-07 -53.438513 -29.179272 -53.603911 8.1018061 -5.2559723 -8.8785844 -21.702337 30.427179 1.6888475 3.1327051
        -7.2265147 -12.788247 -10.035961 -16.346011 -13.774398 17.890079 -47.679746 20.842433 -17.756225 3.9999995 16 -14.000001
        -54.55063 -3.4260552 1.9997832 4.3840189 -36.577098 4.1856538 -2.8722618 - 0.60978054 -7.4959067 2.2905566 -25.261425
        -11.267487 -16.453471 17.049146 -25.000002 -41.390848 29.990693 4.6941811 -49.429588 -17.000001 16.258677 -20 3.0000009
        34.411257 9.6670845 -9.0640263 -7.0000004 22.593992 -9.6908733 16.905489 -0.98546664 -4.0803277 -24.518424 -25.143095
        -43.928334 3.5950763 -33.809501 -20.181024 -8.0000016 -34.045071 15.394894 43.558148 21.039458 -10.880638 27.000001 13.223643
        -39.745818 -2.3821469 -8.0000001 11.469133 -4.5562664 - 3.1587556 6.0963625 -5.4001723 -11.999999 14.19449 -15.097446 10.91707
        -13.566586 16.710402 4.6346789 -31.732319 9.9999996 -6.9435889 -24.712924 -24.270391 -10.600771 - -10.129413 -8.0083832
        -36.087885 -12.039206 -25.109019 -30.560826 3.9999996 6.0000001 -3.9999999 -16.565226 -9.1540172 6.7994796 -19.740231
        15.358281 -5.5813158 7.4179023 -16.030286 -7.0455653 -72.810461 -3.5240217 10 0.99999994 0.39928083 9.9999999 0.99999968
        12.494097 -0.45140464 -26.154807 -8.3119368 -61.325495 19.041131 2.8208384 - -8.8324653 -6.4712442 -25.445999 -13.288929 -
        -11.999999 -4.1411591 52.535995 18.897965 -17.295225 -24.05558 26.020816 -6.4647904 -11.755014 -50.422829 10.653659 30.307462
        -4.1803467 -37.084039 -5.0000004 -6.0696878 -34.712629 43.121523 -60.004768 14.052775 -20.585894 8.3178438 -34.444303
        -9.2860516 0.64934763 -1.1673104 -32.000002 38.528875 9.388361 -2.8278429 -50.271907 20.630943 22.641926 44.963166 -4.0000005
        -34.006194 5.5249094 39.526527 14.26599 12.60334 -26.321254 -2.1787611 - -7.420261 9.9684061 -27.847426 -48.65315 16.434213
        49.753334 18.021947 -6.919427 -0.45573575 -7.9049912 32.337705 -16.65582 16.249312 28.484618 39.080338 12.300016 10.659816
        -1.6132966 -1.9438435 1.4473171 -4.962078 0.99999919 2.9316746 -26.130781 -19.924125 -9.9999997 -27 -20.000001 -12.000001
        -13.000001 -7.0000004 17.221016 -16.040259 0.09791955 -17.459419 -5.0000006 -1.4674659 -32.979577 37.690191 -20.355268
        -4.3502258 2.1337208 -19.455688 11.009527 11 17.388769 -75.460203 11.710342 4.2191332 -4.0000007 18.966162 17.503157 14.000001
        -6.0000007 -48.846355 4.4381264 -9.8410068 -18.798151 -30.359462 -24.272177 19.571042 -7.3736098 -22.000001 11.331058
        10.056183 -0.536514 - -14.197186 6.1235194 13.995597 -24.868384 -18.039852 - 7.0000008 1.6981398 -11.999999 -26.217453
        14.633596 -36.920626 -7.9061435 25.241096 -11 15.553017 2.8806923 -38.806611 - -23.409081 30.999999 -17.536925 -1.1937065
        -13.072489 -9.516357 56 -8.552409 21.48468 -12.000001 12.289117 21.573472 -3.9550903 4.7316267 -12.580357 39.944956 -8.052291
        -38.069135 10.700315 58.459958 -8.9101435 -8.3910498 -6.7375187 5.8770388 -57.83008 13.446505 -9.3757822 35.56747 21.999999
        21.280765 -24.599905 9.2402489 -19.263021 8.1800753 3.7970486 12.233346 -14.029704 -38.32335 2.7737008 -22.231913 29.520673
        13.999999 -22.820002 -22.321502 -29.577844 -47.997763 -2.1183345 1.112394 29.783384 13.832055 -14.815947 -2.4673841 -5.9999997
        26 4.1801919 4.1765443 24.501201 -18.486149 -16.108938 -2.0000006 0.9999988 9.0000005 -3.3782427 0.59658483 4.9999994
        0.97905496 -10.962417 -13.013441 -35 -75.830691 10.129512 -1.5247894 32.095371 -15.764913 6.232702 -17.763454 -20.778813
        -54.787139 -35.808459 -2.8107303 1.5932386 2.6476962 -26.000001 10.106038 0.99999833 -19.168593 25.152151 28 5.3742122
        -8.0000017 13.906932 19.594068 -9.7750477 -18.823484 -11.44924 -39.822868 -30.484593 -3.0189238 -13.69707 -18.902211
        -2.3396155 -32.000001 10.060264 26.01388 -42.728784 10.083486 25.338451 -76.17655 8 -30.018422 -29.996448 -3.1827204
        -9.3940307 -35.000002 -2.8467367 6.2079465 -4.1839582 -6.4881743 -38.230021 -9.6609896 -6.4913015 33.157046 -5.0000005
        -4.0000005 -3.8563069 -9.1205104 -7.2193692 -10.256854 -39.23464 -33.884698 -5.1125487 0.72614954 4.7651519 6.0763653
        -3.7036152 0.39471278 2.0000005 -11 -31.04444 -5.8124113 -40.324801 30.801894 -19.000001 7.855139 -11.418112 -44.231223
        -22.688255 -4.542315 20.679907 -32.107548 4.6926384 -68.901872 -6.0000005 5.357611e-07 -28.11944 -13.070717 -19.658283
        0.38158298 -11.953767 -11 -16.327331 41.671081 -6.8775095 - -31.380499 -31.619559 -24.598657 -5.0565237 -36 -1.8347904
        2.0000008 -14.008037 -22.365834 36.13028 17.161941 -6.7321008 -34.384966 10.355175 -19.623413 20.402036 -22.961517 11.564062
        21.314438 8.0000005 39.973073 -5.8619161 -27.755331 -9.6397753 -22.10779 -5.3557475 8.9999989 4.7023269 46.036302 -18.999999
        11.748502 9.9999993 7.7812335 -13.970685 -1.00961 3.3722996 -19.265903 -2.9215645 -11.655529 22.526084 -9.2771713 -4.9994241
        -2.2911817 -41.430261 10.843399 -20.340274 9.3973469 -16.14783 -5.9658914 20.319676 -24.711925 -0.064628897 -13.670523
        -46.000001 -18.767238 0.088869787 3.608431 -28.947168 - 16.543402 -12.754737 12.28962 -22.674103 10.060605 - -9.6861035
        -25.070388 -14.512394 65 16.999999 -20.922556 39.709569 -8.8359741 12.865105 -11.151875 -15.450035 -19.211206 - -3.0484861
        -19.000002 6.9999995 -25.829299 -25 5.9999995 -26.370799 -26 -27.500257 -17.334462 -2.5038032 -28.000001 -25.723999 -59.918558
        -38.220371 16.761734 -22.116198 -27.000002 -22.381971 11.816284 -58.487222 5.9814398 -16.731116 -46.518635 0.1788649
        -33.862787 24.677712 6.9999989 0.36599905 -47.74589 -15 13.999999 -23.288938 23.314117 -34.000002 -15.588419 -7.5606957
        16.942532 -6.9999997 7.1746581 -17.989252 -9.7723347 -21.55968 -34.489163 -11.807759 18.185193 21.315892 -8 -18.027098
        -15.687128 -23.130081 -37.328405 -25.649166 9.0000008 18.626726 -30.771455 -28.550305 -5.0356359 -4.0000006 - -45.254745
        22.571248 -48.000001 15.604995 -10.618313 -42.949187 -40.787686 -55.276093 -30.45354 6.6623331 -66.050193 -16.557172
        -9.0000012 -15.479839 -24 11.092413 -13.199547 -29.175527 8.0209457 -19.348078 21.39626 -1.8508122 -15.133813 -39.136212
        -30.016456 -56.367 -13.011841 -12.268257 23 -9.0000004 16.000001 13.963881 -12.430805 -21.748056 -3.5239988 -23.155653
        -5.7237972 23.805685 -39.953697 -34.909609 -15 -9.4576747 18.386583 -50.729526 -26.703329 -24.169028 -4.29577 -44.189909
        4.5753875 -4.1946585 11 3.9999979 19.98774 -16.206685 9.9999999 11.896657 - -42.077763 -19.999999 - -0.26992945 -11.329225
        -4.8582103 0.027116772 4.0513152 -37.432883 -28.000003 -31.142074 -38.000001 36.249408 -22.04952
        """

    /// The models of the family whose answer is another than `reference`, with what it is and why.
    ///
    /// - The first ten: in exact fractions the point of the answer misses no side by as much as the
    ///   rule allows without its part for rounding, so it is a point of the problem that the reference
    ///   solved, and better than what that run ended with. These are the answers of the search as
    ///   it was before the repair, too.
    /// - 831: the point misses one side, of a row with an activity of 5.7e7, by 1.01 times that, a
    ///   billionth more, which the rule takes for rounding. Before the repair the answer was the
    ///   reference's 22.526084, and this admitted point worth 19.0 was the better one.
    /// - 67: the point is one of the final check's rule (the checker of §13.4 accepts it, the rule for
    ///   incumbents refuses it), and shown to be the best of those (§13.17, items 102 and 103).
    static let otherThanReference: [Int: Double] = [
        173: -58.4146871, 376: 27.7720170, 498: -6.82066612, 608: -12.0000005, 611: -12.9021985,
        614: 7.99999964, 654: -10.3638777, 791: -34.6320739, 850: -1.4687351, 947: -29.9912387,
        831: 19.0000004, 67: -52.1192393,
    ]

    /// The parts of the reading on the smallest node there is: x0 whole and x1 not, both in 0...1,
    /// x0 + x1 ≥ 1 + `by`, and the node x0 ≤ 0, which no point meets where `by` is above 0.
    static func smallest(by: Double) -> CompiledLP {
        denseMIP(c: [0, 1], rows: [[1, 1]], rl: [1 + by], ru: [.infinity], xl: [0, 0], xu: [1, 1], integer: [0])
    }
    static let node = [BoundChange(column: 0, lower: 0, upper: 0)]

    static func reading(of lp: CompiledLP) -> RuleReading {
        RuleReading(lp.withSidesAsAdmitted(feasibility: 1e-7), searched: lp)
    }
}

@Suite struct AdmittedOptimumTests {
    private typealias A = AdmittedOptimum
    private typealias G = ReviewTRE01Group

    // MARK: The planted family

    /// The answers of the finding, by name: the models on which the default search, or the one without
    /// the presolve's rules, was `.optimal` at a worse value than a point its own rule admits, or had two
    /// optima; and two more, 270 and 52, that end on their optimum since. The values are those of
    /// `AdmittedOptimum.reference`.
    @Test(arguments: [
        (52, true, 12.0000004), (63, true, 4.99999991), (85, true, -16.7012368), (155, true, -0.298806257),
        (270, true, -5.9205577), (406, true, -25.0000016), (536, true, 39.5265276), (772, true, -11.4181116),
        (778, true, 4.69263835), (793, true, -31.619559), (980, true, 10.9999999),
        (52, false, 12.0000004), (63, false, 4.99999991), (85, false, -16.7012368), (155, false, -0.298806257),
        (772, false, -11.4181116), (778, false, 4.69263835), (793, false, -31.619559), (980, false, 10.9999999),
    ] as [(Int, Bool, Double)])
    func theSearchEndsOnTheOptimumOfItsOwnRule(seed: Int, rules: Bool, optimum: Double) async throws {
        let lp = G.planted(UInt64(seed))
        #expect(A.agree(try #require(A.reference[seed - 1]), optimum))
        for method in [Simplex.Method.primal, .dual] {
            let answer = try await G.search(method, rules: rules).solve(lp, context: SolveContext())
            #expect(answer.status == .optimal, "\(method): \(answer.status)")
            let value = try #require(answer.objectiveValue)
            #expect(A.agree(value, optimum), "\(method): \(value)")
        }
    }

    /// (i) of the finding, on the whole family: two `.optimal` answers of one model agree to the gap.
    @Test func noModelOfTheFamilyHasTwoOptima() async throws {
        let answers = try await A.planted.value
        var two: [String] = []
        for k in stride(from: 0, to: answers.count, by: 2) {
            let (a, b) = (answers[k], answers[k + 1])
            guard a.status == .optimal, b.status == .optimal, let x = a.objective, let y = b.objective else { continue }
            if !A.agree(x, y) { two.append("\(a.name): \(x) primal, \(y) dual") }
        }
        #expect(two == [])
    }

    /// (ii) of the finding, on the whole family: an `.optimal` answer is the optimum among the points
    /// that the rule for incumbents takes. The twelve that are not the reference's are named in
    /// `otherThanReference`, with the reason.
    @Test func everyOptimalAnswerOfTheFamilyIsTheOptimumOfTheRule() async throws {
        let answers = try await A.planted.value
        try #require(answers.count == 2000 && A.reference.count == 1000)
        var wrong: [String] = [], optimal = 0
        for answer in answers where answer.status == .optimal {
            optimal += 1
            let seed = try #require(Int(answer.name)), value = try #require(answer.objective)
            let right = A.otherThanReference[seed] ?? A.reference[seed - 1]
            if !(right.map { A.agree($0, value) } ?? false) {
                wrong.append("\(seed) \(answer.method): \(value), not \(right.map { "\($0)" } ?? "infeasible")")
            }
        }
        #expect(wrong == [])
        // 628 with the primal simplex and 632 with the dual one when this was written.
        #expect(optimal >= 1260, "\(optimal) answers are optimal")
    }

    // MARK: The models that must not notice

    /// (iii) of the finding: on 1,300 models without anything on the edge of a tolerance the statuses
    /// and the objectives, to nine digits, are those of the search before the repair, one by one. The
    /// digest was taken from that search's answers.
    @Test func theAnswersOfHealthyModelsAreWhatTheyWere() async throws {
        let answers = try await A.answers(to: HealthyModels.all)
        try #require(answers.count == 2600)
        var digest: UInt64 = 0xCBF2_9CE4_8422_2325, optimal = 0, infeasible = 0
        for answer in answers {
            let word: String
            switch answer.status {
            case .optimal: (word, optimal) = ("optimal", optimal + 1)
            case .infeasible: (word, infeasible) = ("infeasible", infeasible + 1)
            default: word = "\(answer.status)"
            }
            let value = answer.objective.map { String(format: "%.9g", $0 + 0) } ?? "-"
            for byte in "\(answer.name) \(answer.method) \(word) \(value)\n".utf8 {
                digest = (digest ^ UInt64(byte)) &* 0x100_0000_01B3
            }
        }
        #expect(optimal == 2200)
        #expect(infeasible == 400)
        #expect(digest == 0xFCCD_53BC_6B6D_F5A4)
    }

    /// A healthy model can have a part that was closed by less than the rule allows, where nothing
    /// better is: of the 1,300 these seven. The second search shows it, and the answer, its word and
    /// its counts are what they were.
    @Test(arguments: [
        ("small-28", Simplex.Method.primal), ("small-45", .primal), ("small-99", .primal), ("small-173", .primal),
        ("small-226", .primal), ("pureint-164", .primal), ("pureint-166", .dual),
    ])
    func aHealthyModelWithAnOpenPartKeepsItsAnswer(name: String, method: Simplex.Method) async throws {
        let lp = try #require(HealthyModels.all.first { $0.name == name }).lp
        let answer = try await G.search(method).solve(lp, context: SolveContext())
        #expect(answer.status == .optimal)
        #expect(answer.warnings == [])
        // What a second search with nothing to find ends with, asked directly.
        let point = try #require(answer.primal)
        let second = try await G.search(method).bestAdmitted(
            better: point, on: lp, after: answer.nodesProcessed, context: SolveContext())
        #expect(second.status == .infeasible)
        #expect(second.bound != nil)
        #expect(second.primal == nil)
    }

    // MARK: The second search

    /// The answer of the second search is whole: its point is the last of the history, its bound is
    /// its own, its nodes and iterations are counted, and the warning names what the first ended with.
    @Test func theAnswerOfTheSecondSearchIsWhole() async throws {
        let lp = G.planted(406)
        let answer = try await G.search(.primal).solve(lp, context: SolveContext())
        #expect(answer.status == .optimal)
        let value = try #require(answer.objectiveValue), bound = try #require(answer.bound)
        #expect(abs(try #require(answer.incumbentHistory.last).objective - value) <= 1e-9)
        #expect(answer.incumbentHistory.count == answer.incumbents)
        #expect(bound <= value + 1e-9 && A.agree(bound, value))
        #expect(answer.nodesProcessed == 2)
        #expect(answer.warnings.count == 1)
        #expect(answer.warnings.first?.contains("the first search ended with -21.42") == true)
        let point = try #require(answer.primal)
        #expect(IncumbentRule.admits(point, on: lp, feasibility: 1e-7))
        #expect(FinalCheck.isAcceptedByTheChecker(point, on: lp))
        #expect(abs(lp.objective(at: point) - value) <= 1e-9)
    }

    /// (B) of the finding: where the second search ends before it has shown the one or the other, the
    /// point is not called optimal. The first search of model 85 takes four nodes and the second four;
    /// a limit of five leaves it one.
    @Test func anAnswerThatTheSecondSearchLeavesOpenIsNotCalledOptimal() async throws {
        let lp = G.planted(85)
        var search = G.search(.primal)
        search.nodeLimit = 5
        let answer = try await search.solve(lp, context: SolveContext())
        #expect(answer.status == .feasible(stoppedBy: .searchExhausted))
        #expect(answer.warnings.contains(BranchAndBound<Simplex>.openPartWarning))
        #expect(try #require(answer.objectiveValue) <= -13.698)
        let point = try #require(answer.primal)
        #expect(IncumbentRule.admits(point, on: lp, feasibility: 1e-7))
    }

    /// A second search has a limit on its nodes: four times those of the first, at least 100, and what
    /// is left of the caller's.
    @Test func theSecondSearchHasALimit() {
        var search = G.search(.primal)
        #expect(search.nodesOfASecondSearch(after: 3) == 100)
        #expect(search.nodesOfASecondSearch(after: 1000) == 4000)
        search.nodeLimit = 1200
        #expect(search.nodesOfASecondSearch(after: 1000) == 200)
        #expect(search.nodesOfASecondSearch(after: 1200) == 1)
    }

    // MARK: The parts

    /// Where the sides stand: 1e-7 of a row's unit further out, 1e-7 for a bound, the last whole number
    /// within 1e-7 for a bound of an integer column, and what a side of integer columns alone is read by.
    @Test func theSidesStandWhereTheRuleReadsThem() {
        let lp = denseMIP(
            c: [1, 1, 1], rows: [[4, 0, 2], [1e-3, 0, 1e-3], [3, 2, 0]], rl: [1, -.infinity, 2], ru: [2, 1, .infinity],
            xl: [0.99999995, 1.00000005, -1], xu: [2.00000005, 3, 1], integer: [0, 1])
        let wide = lp.withSidesAsAdmitted(feasibility: 1e-7)
        #expect(wide.xl == [1, 1, -1 - 1e-7])
        #expect(wide.xu == [2, 3, 1 + 1e-7])
        #expect(wide.rl[0] == 1 - 1e-7 && wide.ru[0] == 2 + 1e-7)
        #expect(wide.rl[1] == -.infinity && wide.ru[1] == 1 + 1e-10)
        // 1e-6 for whole numbers this small (`SideReading.reach`).
        #expect(abs(wide.rl[2] - (2 - 1e-6)) < 1e-12 && wide.ru[2] == .infinity)
        let half = lp.withSidesAsAdmitted(feasibility: 1e-7, share: 0.5)
        #expect(half.xl == [1, 1, -1 - 0.5e-7] && half.rl[0] == 1 - 0.5e-7 && half.rl[2] == wide.rl[2])
    }

    /// Every planted point of the family stands at nine tenths of what the rule allows, and is a point
    /// of the problem with its sides moved out: with no tolerance at all, but for rounding.
    @Test func everyPlantedPointIsWithinTheSidesAsRead() {
        for seed in UInt64(1)...1000 {
            let (lp, point) = ReviewTRE01Step3.planted(seed: seed, mixed: true)
            let wide = lp.withSidesAsAdmitted(feasibility: 1e-7)
            #expect(IncumbentRule.admits(point, on: wide, feasibility: 0), "seed \(seed)")
        }
    }

    /// A node that is empty by 5e-8 is open for the rule, and one that is empty by 1e-6 is closed.
    @Test func aCertificateWorthLessThanTheRuleAllowsLeavesThePartOpen() {
        for (by, open) in [(5e-8, true), (1e-6, false)] {
            let lp = A.smallest(by: by)
            #expect(lp.applying(A.node).farkasCheck([1]).certifies)
            let reading = A.reading(of: lp)
            #expect(!reading.isOpen(below: 0, step: 0))
            reading.close(A.node, emptyBy: nil)
            #expect(!reading.isOpen(below: 0, step: 0))
            reading.close(A.node, emptyBy: [1])
            #expect(reading.isOpen(below: 0, step: 0) == open, "empty by \(by)")
        }
    }

    /// The bound of a closed part, 1 by the multiplier 1 as written, is 1 − 1e-7 for the rule: at the
    /// cutoff 1 that is nothing without an objective step, where 1e-6 is what two objectives of one
    /// answer may differ by, and everything with one.
    @Test func aBoundThatFallsBelowTheCutoffLeavesThePartOpen() {
        let lp = A.smallest(by: 0)
        let reading = A.reading(of: lp)
        reading.close(A.node, boundedBy: nil, near: [0, 1])
        reading.close(A.node, boundedBy: [1, 1], near: [0, 1])
        #expect(!reading.isOpen(below: 1, step: 1))
        reading.close(A.node, boundedBy: [1], near: [0, 1])
        #expect(!reading.isOpen(below: 1, step: 0))
        #expect(!reading.isOpen(below: 1 - 1e-6, step: 1))
        #expect(reading.isOpen(below: 1, step: 1))
        #expect(reading.isOpen(below: 1.00001, step: 0))
    }

    /// An end of an integer column that the root presolve moved further than it moves it on the sides
    /// as read leaves the search open from the start; one that is further out as searched does not.
    @Test func anEndThatThePresolveMovedLeavesTheSearchOpen() {
        let lp = A.smallest(by: 0).withSidesAsAdmitted(feasibility: 1e-7)
        #expect(!RuleReading(lp, searched: lp).isOpen(below: 0, step: 0))
        #expect(RuleReading(lp, searched: lp.withColumnBounds(xl: [1, 0], xu: [1, 1])).isOpen(below: 0, step: 0))
        #expect(!RuleReading(lp, searched: lp.withColumnBounds(xl: [0, 1], xu: [2, 1])).isOpen(below: 0, step: 0))
    }

    /// The searches that keep no reading: the second one of an answer, and one that looks for any point.
    @Test func aSecondSearchAndASearchForAPointKeepNoReading() {
        let lp = A.smallest(by: 0)
        var search = G.search(.primal)
        #expect(search.ruleReading(of: lp, searched: lp) != nil)
        search.objectiveToBeat = 1
        #expect(search.ruleReading(of: lp, searched: lp) == nil)
        search.objectiveToBeat = nil
        search.stopAtFirstIncumbent = true
        #expect(search.ruleReading(of: lp, searched: lp) == nil)
        search.stopAtFirstIncumbent = false
        search.admittedOn = AdmittedPoints(of: lp, feasibility: 1e-7)
        #expect(search.ruleReading(of: lp, searched: lp) == nil)
        #expect(search.admittedOn?.inside.count == 2)
    }
}
