@testable import ZTronLPCore
import ZTronLPNumerics
@testable import ZTronLPTestSupport
import Foundation

let inf = Double.infinity
func denseLP(c: [Double], rows: [[Double]], rl: [Double], ru: [Double], xl: [Double]? = nil, xu: [Double]? = nil, integer: [Int32] = []) -> CompiledLP {
    var t: [(row: Int, col: Int, value: Double)] = []
    for (i, row) in rows.enumerated() { for (j, v) in row.enumerated() where v != 0 { t.append((row: i, col: j, value: v)) } }
    return CompiledLP(a: SparseCSC.fromTriplets(rows: rows.count, cols: c.count, t), c: c, xl: xl ?? c.map { _ in 0 }, xu: xu ?? c.map { _ in inf }, rl: rl, ru: ru, integerColumns: integer)
}
/// `ReviewDEF01Group.healthy`, copied.
func healthy(_ s: Int) -> PlantedInstance {
    var options = ConstructedOptions()
    options.degenerate = s % 5 == 1
    options.freeColumns = s % 5 == 2
    options.rangeRows = s % 5 == 3
    options.maximize = s % 5 == 4
    options.scaleSpread = [0, 2, 4, 6, 8][(s / 5) % 5]
    let base = InstanceGenerator.constructedOptimum(rows: 8 + s % 9, columns: 20 + s % 13, seed: 50_000 + UInt64(s), options: options)
    let rows = InstanceGenerator.planted(base, rows: 6, seed: 60_000 + UInt64(s), kinds: PlantedRowKind.allCases)
    return InstanceGenerator.planted(rows, columns: 14, seed: 70_000 + UInt64(s), kinds: PlantedColumnKind.everyKind)
}
func loop(_ entry: Double, integer: Bool) -> CompiledLP {
    let q = 6.5 - 0x1p-26
    return denseLP(c: [-19.5, q, q, q, 0], rows: [[1, 0, 0, -1, 0], [0, 1, 0, 0, -entry], [0, -1, 1, 0, 0], [0, 0, -1, 1, 0]], rl: [0, 1, 0, 0], ru: [0, 1, 0, 0], integer: integer ? [0, 1, 2, 3, 4] : [])
}
let pair = denseLP(c: [-19.5, 19.5 - 3 * 0x1p-22, 1], rows: [[1, -1, 0], [0, 1e8, 1]], rl: [0, 0], ru: [0, inf])
let beside = denseLP(c: [1, 0, -1e-9], rows: [[1, 1, 0]], rl: [1], ru: [inf])
func fallPair(_ fall: Double) -> CompiledLP { denseLP(c: [19.5 - fall, -19.5], rows: [[1, -1]], rl: [0], ru: [0]) }
let findings: [(String, CompiledLP)] = [("pair", pair), ("loop1", loop(1, integer: false)), ("loop8", loop(8, integer: false)), ("loop16", loop(16, integer: false)), ("beside", beside),
    ("fall22", fallPair(0x1p-22)), ("fall23", fallPair(0x1p-23)), ("fall24", fallPair(0x1p-24)), ("fall26", fallPair(0x1p-26))]

/// A thin fall in a healthy planted LP: a loop of k new columns at 0, moved together by the whole numbers `r`, whose rows
/// among themselves and whose entries in the rows of the healthy part cancel along `r` exactly, and whose costs sum to −fall for
/// a unit of the largest. The healthy optimum with the loop at 0 is a point; the model has no optimum.
func thin(_ s: Int) -> (lp: CompiledLP, ray: [Double], fall: Double, terms: Double) {
    var g = SeededGenerator(seed: 8_800_000 + UInt64(s))
    func pick(_ a: Int, _ b: Int) -> Int { Int.random(in: a...b, using: &g) }
    let lp = healthy(25 * s + [0, 10, 15, 20][s % 4] + (s / 4) % 5).lp.relaxed()
    let k = pick(2, 5)
    // The ray: 1 everywhere, or whole numbers with a power of two last.
    var r = [Double](repeating: 1, count: k)
    if s % 3 == 0 { for i in 0..<k { r[i] = i == k - 1 ? [1.0, 2, 4][pick(0, 2)] : Double(pick(1, 4)) } }
    let largest = r.max()!
    var entries: [(row: Int, col: Int, value: Double)] = []
    for j in 0..<lp.n { for p in lp.a.colStart[j]..<lp.a.colStart[j + 1] { entries.append((row: Int(lp.a.rowIndex[p]), col: j, value: lp.a.values[p])) } }
    var (rl, ru) = (lp.rl, lp.ru)
    // The chain r_{i+1}·z_i − r_i·z_{i+1} = 0; in a third of the models one row of it is left out.
    let chain = (k > 2 && s % 3 == 1) ? k - 2 : k - 1
    for i in 0..<chain {
        entries.append((row: rl.count, col: lp.n + i, value: r[i + 1])); entries.append((row: rl.count, col: lp.n + i + 1, value: -r[i]))
        rl.append(0); ru.append(0)
    }
    // Entries in the rows of the healthy part that cancel along r: +a·r_q on p, −a·r_p on q.
    var used = Set<[Int]>()
    for _ in 0..<pick(0, 4) {
        let i = pick(0, lp.m - 1), p = pick(0, k - 1), q = pick(0, k - 1)
        let a = Double(pick(1, 8)) * [1.0, 0x1p10, 0x1p-10, 0x1p20][pick(0, 3)]
        guard p != q, used.insert([i]).inserted else { continue }
        entries.append((row: i, col: lp.n + p, value: a * r[q])); entries.append((row: i, col: lp.n + q, value: -a * r[p]))
    }
    // Costs that cancel along r but for −fall for each unit of its largest entry.
    let size = [4.0, 19.5, 64, 1000][pick(0, 3)]
    let fall = (1 + Double(pick(0, 7)) / 8) * pow(2, -Double(pick(18, 34)))
    var c = [Double](repeating: 0, count: k), left = 0.0
    for i in 0..<(k - 1) { c[i] = Double(pick(-64, 64)) / 64 * size; left -= c[i] * r[i] }
    c[k - 1] = (left - fall * largest) / r[k - 1]
    let out = CompiledLP(
        a: SparseCSC.fromTriplets(rows: rl.count, cols: lp.n + k, entries), c: lp.c + c, c0: lp.c0, xl: lp.xl + r.map { _ in 0 },
        xu: lp.xu + r.map { _ in inf }, rl: rl, ru: ru, integerColumns: [])
    return (out, [Double](repeating: 0, count: lp.n) + r, fall, zip(c, r).reduce(0) { $0 + abs($1.0 * $1.1) } / largest)
}
