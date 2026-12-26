import Testing
@testable import ZTronLPCore

// `CompiledLP.wholeRay(near:)` and `CompiledLP.provingRay(from:tolerance:)` (repair of group
// DEF-01, finding I): a ray whose fall is too small for `rayCheck` proves an "unbounded" where the
// whole numbers beside it hold with no tolerance, and proves nothing where they do not.
//
// The problems with random entries are checked in `Int`, not by the code under test.

@Suite struct WholeRayTests {
    static let inf = Double.infinity

    static func problem(
        c: [Double], rows: [[Double]], rl: [Double], ru: [Double], xl: [Double]? = nil, xu: [Double]? = nil
    ) -> CompiledLP {
        var entries: [(row: Int, col: Int, value: Double)] = []
        for (i, row) in rows.enumerated() {
            for (j, v) in row.enumerated() where v != 0 { entries.append((i, j, v)) }
        }
        return CompiledLP(
            a: SparseCSC.fromTriplets(rows: rows.count, cols: c.count, entries), c: c,
            xl: xl ?? [Double](repeating: 0, count: c.count), xu: xu ?? [Double](repeating: inf, count: c.count),
            rl: rl, ru: ru)
    }

    /// min -c·x with y = k·x, x, y >= 0: the ray is (1, k), and the objective falls by c/k for
    /// each unit of its largest entry.
    static func tied(cost: Double, ratio: Double) -> CompiledLP {
        problem(c: [-cost, 0], rows: [[-ratio, 1]], rl: [0], ru: [0])
    }

    /// The thin falls of finding F1 of STB-01: `rayCheck` refuses the ray, here it is found from
    /// one of any length and with the rounding of a solve in its entries.
    @Test func aThinFallIsProvedByItsWholeNumbers() {
        for (cost, ratio) in [(1e-5, 1e3), (1e-3, 1e5), (0.05, 1e6), (1e-9, 7)] {
            let lp = Self.tied(cost: cost, ratio: ratio)
            #expect(lp.rayCheck([1, ratio]) == 0, "ratio \(ratio)")
            for length in [1, 1 / ratio, 3e250, 7e-250] {
                let ray = [length * (1 + 0x1p-51), length * ratio * (1 - 0x1p-52)]
                #expect(lp.wholeRay(near: ray) == [1, ratio], "ratio \(ratio), length \(length)")
                #expect(lp.provingRay(from: ray, tolerance: 1e-7) == [1, ratio], "ratio \(ratio), length \(length)")
            }
        }
    }

    /// Entries in proportion to whole numbers that are not multiples of the smallest one, and
    /// entries that are the rounding of zero.
    @Test func theCommonDenominatorIsFound() {
        // 3x = 2y, 5y = 7z: (10, 15, 75/7)·7/5 = (14, 21, 15).
        let lp = Self.problem(
            c: [-1e-9, 0, 0, 0], rows: [[3, -2, 0, 1], [0, 5, -7, 1]], rl: [0, 0], ru: [0, 0])
        let ray: [Double] = [14.0 / 21, 1, 15.0 / 21, -3e-16]
        #expect(lp.wholeRay(near: ray) == [14, 21, 15, 0])
        #expect(lp.wholeRay(near: ray)?.last?.sign == .plus)
        #expect(lp.wholeRay(near: ray.map { -$0 }) == nil, "the other way every column crosses its bound")
    }

    /// A ray that `rayCheck` passes is the proof as it is, bit for bit.
    @Test func aRayThatPassesTheCheckIsLeftAsItIs() {
        let lp = Self.tied(cost: 1, ratio: 3)
        let ray = [1.0 / 3, 1 - 0x1p-50]
        #expect(lp.rayCheck(ray, tolerance: 1e-7) == nil)
        #expect(lp.provingRay(from: ray, tolerance: 1e-7) == ray)
    }

    /// What `rayCheck` refuses for more than the size of the fall is not mended: the direction
    /// leaves the row by 5e-7 where 2e-7 are allowed, although (1, 1) beside it is a ray.
    @Test func aDirectionThatLeavesARowIsRefused() {
        let lp = Self.problem(c: [-1, -1], rows: [[1, -1]], rl: [-Self.inf], ru: [1])
        #expect(lp.wholeRay(near: [1, 1]) == [1, 1])
        #expect((lp.rayCheck([1, 1 - 5e-7], tolerance: 1e-7) ?? 0) > 0)
        #expect(lp.provingRay(from: [1, 1 - 5e-7], tolerance: 1e-7) == nil)
        // One that rises, and one that crosses a bound.
        #expect(Self.problem(c: [1, 0], rows: [[-1, 1]], rl: [0], ru: [0]).provingRay(from: [1, 1], tolerance: 1e-7) == nil)
        #expect(lp.provingRay(from: [-1, -1], tolerance: 1e-7) == nil)
    }

    /// Every condition is decided with no tolerance: a row, a column and an objective that stop
    /// the ray by an amount far within every tolerance stop it.
    @Test func nothingIsLetPass() {
        // A row that holds x at 10^12, and one whose coefficients differ in the last place.
        #expect(Self.problem(c: [-1e-9, 0], rows: [[-3, 1], [1e-12, 0]], rl: [0, -Self.inf], ru: [0, 1]).wholeRay(near: [1, 3]) == nil)
        #expect(Self.problem(c: [-1e-9, 0], rows: [[1, -1], [1 + 0x1p-52, -1]], rl: [0, 0], ru: [0, 0]).wholeRay(near: [1, 1]) == nil)
        // On the side that is missing the same amount stops nothing.
        #expect(
            Self.problem(c: [-1e-9, 0], rows: [[1, -1], [1 + 0x1p-52, -1]], rl: [0, 0], ru: [0, Self.inf]).wholeRay(near: [1, 1])
                == [1, 1])
        // An upper bound, a lower one, and bounds that are not numbers.
        let free = [-Self.inf, -Self.inf]
        let row: [[Double]] = [[1, 1]]
        #expect(Self.problem(c: [-1e-9, 0], rows: row, rl: [0], ru: [0], xl: free).wholeRay(near: [1, -1]) == [1, -1])
        #expect(Self.problem(c: [-1e-9, 0], rows: row, rl: [0], ru: [0], xl: [-Self.inf, 0]).wholeRay(near: [1, -1]) == nil)
        #expect(Self.problem(c: [-1e-9, 0], rows: row, rl: [0], ru: [0], xl: free, xu: [1e300, Self.inf]).wholeRay(near: [1, -1]) == nil)
        #expect(Self.problem(c: [-1e-9, 0], rows: row, rl: [0], ru: [0], xl: free, xu: [.nan, Self.inf]).wholeRay(near: [1, -1]) == nil)
    }

    /// Costs that are flat along the ray as they are typed, and whose doubles fall by 8e-17: the
    /// fall is the rounding of the costs, and proves nothing. One unit more of the last cost does.
    @Test func aFallOfTheLastPlaceOfTheCostsProvesNothing() {
        let rows: [[Double]] = [[1, -1, 0], [0, 1, -1]]
        let flat = Self.problem(c: [0.1, 0.7, -0.8], rows: rows, rl: [0, 0], ru: [0, 0])
        #expect(flat.c.reduce(0, +) < 0)
        #expect(flat.wholeRay(near: [1, 1, 1]) == nil)
        let falling = Self.problem(c: [0.1, 0.7, -0.8 - 4 * 0.8.ulp], rows: rows, rl: [0, 0], ru: [0, 0])
        #expect(falling.wholeRay(near: [1, 1, 1]) == [1, 1, 1])
    }

    /// The sums are exact where doubles added one after the other are not: 2^60 + 1 - 2^60 is 1,
    /// and a row that may not rise is left by it.
    @Test func theSumsAreExact() {
        let rows: [[Double]] = [[0x1p60, 1, -0x1p60]]
        #expect(((0x1p60 + 1) - 0x1p60) == 0)
        let stopped = Self.problem(c: [0, -1e-9, 0], rows: rows, rl: [-Self.inf], ru: [5])
        #expect(stopped.wholeRay(near: [1, 1, 1]) == nil)
        let open = Self.problem(c: [0, -1e-9, 0], rows: rows, rl: [5], ru: [Self.inf])
        #expect(open.wholeRay(near: [1, 1, 1]) == [1, 1, 1])
        // Products beyond the doubles, or too small for what they round away, decide nothing.
        for size in [1e308, 0x1p-1000] {
            let far = Self.problem(c: [-1e-9, 0], rows: [[-size, size]], rl: [0], ru: [0])
            #expect(far.wholeRay(near: [1, 1]) == (size > 1 ? [1, 1] : nil), "\(size)")
            #expect(Self.problem(c: [-1e-9, 0], rows: [[-size, size / 3]], rl: [0], ru: [0]).wholeRay(near: [1, 3]) == nil, "\(size)")
        }
    }

    @Test func whatIsNoDirectionProvesNothing() {
        let lp = Self.tied(cost: 1, ratio: 2)
        for ray in [[], [1], [1, 2, 3], [0, 0], [.nan, 1], [1, .infinity]] as [[Double]] {
            #expect(lp.wholeRay(near: ray) == nil && lp.provingRay(from: ray, tolerance: 1e-7) == nil, "\(ray)")
        }
        // No small whole numbers: the golden ratio, and the rows would not have it either.
        #expect(lp.wholeRay(near: [1, 1.618033988749895]) == nil)
    }

    /// 300 problems with a planted ray in whole numbers up to 1000 and rows of whole numbers that
    /// cancel along it, asked with the rounding of a solve in the ray. Each is found, and found
    /// true in `Int`. With one coefficient of one row moved by 1 the ray is none, and none is found.
    @Test func plantedRaysAreFoundAndMovedOnesAreNot() {
        var state: UInt64 = 0x5DEF_0109
        func next(_ bound: Int) -> Int {
            state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return Int((state >> 33) % UInt64(bound))
        }
        for seed in 0..<300 {
            let n = 3 + next(6), m = 1 + next(3)
            let planted = (0..<n).map { _ in 1 + next(1000) }
            var rows: [[Int]] = []
            for _ in 0..<m {
                var row = [Int](repeating: 0, count: n)
                // Pairs that cancel: planted[k]·e_j - planted[j]·e_k.
                for _ in 0..<2 {
                    let j = next(n), k = (j + 1 + next(n - 1)) % n
                    row[j] += planted[k]
                    row[k] -= planted[j]
                }
                rows.append(row)
            }
            let cost = 1 + next(5)
            func lp(_ rows: [[Int]]) -> CompiledLP {
                var c = [Double](repeating: 0, count: n)
                c[next(n)] = -Double(cost) * 0x1p-40
                return Self.problem(
                    c: c, rows: rows.map { $0.map(Double.init) }, rl: [Double](repeating: 0, count: m),
                    ru: [Double](repeating: 0, count: m))
            }
            let length = Double(1 + next(1 << 20)) / 1024
            let ray = planted.map { Double($0) * length * (1 + Double(next(9) - 4) * 0x1p-50) }
            guard let whole = lp(rows).wholeRay(near: ray) else {
                Issue.record("seed \(seed): the planted ray \(planted) is not found")
                continue
            }
            let found = whole.map { Int($0) }
            #expect(rows.allSatisfy { row in zip(row, found).reduce(0) { $0 + $1.0 * $1.1 } == 0 }, "seed \(seed)")
            #expect(zip(planted, found).allSatisfy { $0 * found[0] == $1 * planted[0] }, "seed \(seed): \(found)")

            var moved = rows
            moved[next(m)][next(n)] += 1
            #expect(lp(moved).wholeRay(near: ray) == nil, "seed \(seed)")
        }
    }
}
