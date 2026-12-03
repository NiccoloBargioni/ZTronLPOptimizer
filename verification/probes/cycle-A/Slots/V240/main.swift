// Probe V240 (implementation run, finding N-2): a CP-SAT row whose side passes 2^63 before
// the row's common divisor is removed. 2^23·x + 2^24·y ≥ 2^64 − 2^24, x, y integer in
// [0, 2^40]: the reduced row x + 2y ≥ 2^41 − 2 is feasible (x = 0, y = 2^40 − 1), and so is
// the mirror ≤ row. A control states the same reduced rows with small coefficients.
// Build: swift build --product V240   Run: .build/debug/V240
import ZTronLPOptimizer
import ZTronLPTestSupport

let p23 = 8_388_608.0
let p24 = 16_777_216.0
let p40 = 1_099_511_627_776.0
let side = 18_446_744_073_709_551_616.0 - p24
precondition(side == p24 * (p40 - 1), "2^64 - 2^24 is not exact")

func row(_ a: Double, _ b: Double) -> SparseCSC {
    SparseCSC.fromTriplets(rows: 1, cols: 2, [(row: 0, col: 0, value: a), (row: 0, col: 1, value: b)])
}

let cases: [(String, CompiledLP)] = [
    ("big >=  min x+y s.t. 2^23 x + 2^24 y >= 2^64 - 2^24",
     CompiledLP(a: row(p23, p24), c: [1, 1], xl: [0, 0], xu: [p40, p40], rl: [side], ru: [.infinity],
                integerColumns: [0, 1])),
    ("small >= min x+y s.t. x + 2y >= 2^41 - 2",
     CompiledLP(a: row(1, 2), c: [1, 1], xl: [0, 0], xu: [p40, p40], rl: [2 * p40 - 2], ru: [.infinity],
                integerColumns: [0, 1])),
    ("big <=  max x+y s.t. 2^23 x + 2^24 y <= 2^64 - 2^24",
     CompiledLP(a: row(p23, p24), c: [-1, -1], sense: .maximize, xl: [0, 0], xu: [p40, p40], rl: [-.infinity],
                ru: [side], integerColumns: [0, 1])),
    ("small <= max x+y s.t. x + 2y <= 2^41 - 2",
     CompiledLP(a: row(1, 2), c: [-1, -1], sense: .maximize, xl: [0, 0], xu: [p40, p40], rl: [-.infinity],
                ru: [2 * p40 - 2], integerColumns: [0, 1])),
]

var context = SolveContext()
context.timeLimit = 10
for (name, lp) in cases {
    for (label, strategy) in [("CPSAT()", CPSAT(deterministic: true)),
                              ("CPSAT(lpPropagator: false)", CPSAT(lpPropagator: false, deterministic: true))] {
        do {
            let r = try await strategy.solve(lp, context: context)
            let x = r.primal.map { "\($0)" } ?? "-"
            let violation = r.primal.map { lp.maxViolation(at: $0) }
            print("\(name) | \(label) | \(r.status) | objective \(r.objectiveValue.map { "\($0)" } ?? "-") | x \(x) | violation \(violation.map { "\($0)" } ?? "-") | \(r.warnings)")
        } catch {
            print("\(name) | \(label) | threw \(error)")
        }
    }
}
