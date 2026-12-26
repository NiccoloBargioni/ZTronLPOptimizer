// Closing review of group PRE-16 (2026-12-14): small random problems with planted multiples
// of their columns (ratios of both signs, costs in the ratio or not, boxes of every kind),
// through both simplex methods and the interior point with their default options, against
// the dual simplex without presolve. Prints what it counted. Target: ZTronLPBranchAndBoundTests.

import Testing
import ZTronLPCore
import ZTronLPInteriorPoint
import ZTronLPSimplex

private struct LCG {
    var state: UInt64
    mutating func next() -> UInt64 {
        state = state &* 6364136223846793005 &+ 1442695040888963407
        return state >> 33
    }
    mutating func pick<T>(_ values: [T]) -> T { values[Int(next() % UInt64(values.count))] }
    mutating func chance(_ percent: UInt64) -> Bool { next() % 100 < percent }
}

@Suite struct ReviewPRE16GroupRandomDuplicatesTests {
    static let inf = Double.infinity

    static func instance(_ seed: UInt64) -> CompiledLP {
        var rng = LCG(state: seed &* 7919 &+ 17)
        let m = 2 + Int(rng.next() % 3)
        let base = 3 + Int(rng.next() % 3)
        var columns: [[Double]] = []
        var c: [Double] = []
        for _ in 0..<base {
            columns.append((0..<m).map { _ in rng.chance(70) ? Double(Int(rng.next() % 7) - 3) : 0 })
            c.append(Double(Int(rng.next() % 9) - 4))
        }
        for _ in 0..<(2 + Int(rng.next() % 3)) {
            let of = Int(rng.next() % UInt64(columns.count))
            let ratio: Double = rng.pick([-2, -1, -0.5, 0.5, 1, 3])
            columns.append(columns[of].map { $0 * ratio })
            c.append(rng.chance(70) ? c[of] * ratio : Double(Int(rng.next() % 9) - 4))
        }
        let n = columns.count
        var xl: [Double] = []
        var xu: [Double] = []
        for _ in 0..<n {
            let box: (Double, Double) = rng.pick([(0, inf), (-inf, 0), (0, 1), (-1, 2), (-inf, inf), (0.5, 4), (0, inf), (0, 3)])
            xl.append(box.0)
            xu.append(box.1)
        }
        var rl: [Double] = []
        var ru: [Double] = []
        for _ in 0..<m {
            let b = Double(Int(rng.next() % 9) - 4)
            switch rng.next() % 4 {
            case 0: rl.append(b); ru.append(inf)
            case 1: rl.append(-inf); ru.append(b)
            case 2: rl.append(b); ru.append(b)
            default: rl.append(b); ru.append(b + 3)
            }
        }
        var entries: [(Int, Int, Double)] = []
        for j in 0..<n { for i in 0..<m where columns[j][i] != 0 { entries.append((i, j, columns[j][i])) } }
        return CompiledLP(a: SparseCSC.fromTriplets(rows: m, cols: n, entries), c: c, xl: xl, xu: xu, rl: rl, ru: ru)
    }

    static func miss(_ x: [Double]?, on problem: CompiledLP) -> Double {
        guard let x else { return 0 }
        var worst = 0.0
        var activity = [Double](repeating: 0, count: problem.m)
        for j in 0..<problem.n {
            worst = max(worst, problem.xl[j] - x[j], x[j] - problem.xu[j])
            for p in problem.a.colStart[j]..<problem.a.colStart[j + 1] { activity[Int(problem.a.rowIndex[p])] += problem.a.values[p] * x[j] }
        }
        for i in 0..<problem.m { worst = max(worst, problem.rl[i] - activity[i], activity[i] - problem.ru[i]) }
        return worst
    }

    @Test func theEnginesAgreeWithTheSolveWithoutPresolve() async throws {
        var merged = 0, fired = 0, optimal = 0, infeasible = 0, unbounded = 0, other = 0, disagreements = 0, warned = 0, secondRuns = 0
        var refusedRays = 0, refusedRaysWithP8 = 0, refusedRaysOnAnOptimum = 0
        for seed in 0..<600 as Range<UInt64> {
            let lp = Self.instance(seed)
            let pre = Presolve.run(lp)
            let firings = pre.statistics.fired(.duplicateColumns)
            if firings > 0 { fired += 1; merged += firings }
            let reference = try await Simplex(.dual, presolve: false).solve(lp)
            switch reference.status {
            case .optimal: optimal += 1
            case .infeasible: infeasible += 1
            case .unbounded: unbounded += 1
            default: other += 1
            }
            var answers: [(String, SolveStatus, Double?, Double, [String])] = []
            for method in [Simplex.Method.dual, .primal] {
                let a = try await Simplex(method).solve(lp)
                answers.append(("simplex \(method)", a.status, a.objectiveValue, Self.miss(a.status == .optimal ? a.primal : nil, on: lp), a.warnings))
            }
            let ip = try await InteriorPoint().solve(lp)
            answers.append(("interior point", ip.status, ip.objectiveValue, Self.miss(ip.status == .optimal ? ip.primal : nil, on: lp), ip.warnings))
            for (name, status, objective, miss, warnings) in answers {
                if !warnings.isEmpty { warned += 1 }
                if warnings.contains(where: { $0.contains("without presolve") }) { secondRuns += 1 }
                if warnings.contains(where: { $0.contains("improves forever, but its ray does not pass") }) {
                    refusedRays += 1
                    if firings > 0 { refusedRaysWithP8 += 1 }
                    if reference.status == .optimal { refusedRaysOnAnOptimum += 1 }
                }
                var same = status == reference.status
                if same, let a = objective, let b = reference.objectiveValue { same = abs(a - b) <= 1e-6 * (1 + abs(b)) }
                if !same || miss > 1e-6 {
                    disagreements += 1
                    print("MEASURE random seed \(seed), \(name): \(status) \(String(describing: objective)), miss \(miss); without presolve \(reference.status) \(String(describing: reference.objectiveValue)); P8 fired \(firings); warnings \(warnings)")
                }
            }
        }
        print("MEASURE random: 600 problems, P8 fired on \(fired) (\(merged) firings); without presolve \(optimal) optimal, \(infeasible) infeasible, \(unbounded) unbounded, \(other) other; answers that differ \(disagreements) of 1800; answers with a warning \(warned), of them solved again without presolve \(secondRuns); a refused ray of the presolve \(refusedRays) (on a problem where P8 fired \(refusedRaysWithP8); on a problem with an optimum \(refusedRaysOnAnOptimum))")
        #expect(fired > 100)
    }
}
