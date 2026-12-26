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
        var (model, point) = columns(&rng, n, 1)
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
        point = []
        return model
    }

    /// Mixed, with equality rows, ordinary data.
    static func mixed(_ seed: Int) -> Model {
        var rng = PythonRandom(UInt32(700_000 + seed))
        let n = rng.integer(7, 11), m = rng.integer(3, 6)
        var (model, point) = columns(&rng, n, 0.6)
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
        point = []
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
    static let planted = Task { try await answers(to: (1...1000).map { ("\($0)", ReviewTRE01Group.planted($0)) }) }

    /// The optimum of seeds 1 to 1000 among the points that the rule takes: HiGHS 1.16.1 at tolerances
    /// of 1e-9 and an exact gap, on the model with every side moved out by 1e-7 of its row's unit and
    /// every bound by 1e-7 (`ownrule.py` of the repair passes). "-" is infeasible, "?" no answer.
    static let reference: [Double?] = table.split(whereSeparator: \.isWhitespace).map { Double($0) }

