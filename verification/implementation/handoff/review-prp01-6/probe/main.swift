@testable import ZTronLPCore

let inf = Double.infinity

func problem(
    _ rows: [[Double]], rl: [Double], ru: [Double], xl: [Double], xu: [Double], integerColumns: [Int32] = []
) -> CompiledLP {
    var entries: [(row: Int, col: Int, value: Double)] = []
    for (i, row) in rows.enumerated() {
        for (j, value) in row.enumerated() where value != 0 { entries.append((i, j, value)) }
    }
    return CompiledLP(
        a: SparseCSC.fromTriplets(rows: rows.count, cols: xl.count, entries),
        c: [Double](repeating: 0, count: xl.count), xl: xl, xu: xu, rl: rl, ru: ru,
        integerColumns: integerColumns)
}

func run(_ name: String, _ lp: CompiledLP, setup: (inout LinearPropagator) -> Void = { _ in }) {
    var p = LinearPropagator(lp)
    setup(&p)
    let r = p.propagate(workLimit: .max)
    print(name, r, "lower", p.lower, "upper", p.upper)
}

// P1: order dependence, continuous. row A: 1e-3 x <= 3e-3 - 5e-8 ; row B: x >= 3. x in [0, 10].
// x = 3 satisfies B exactly and misses A by 5e-8 < tau.
let aFirst = problem([[1e-3], [1]], rl: [-inf, 3], ru: [3e-3 - 5e-8, inf], xl: [0], xu: [10])
let bFirst = problem([[1], [1e-3]], rl: [3, -inf], ru: [inf, 3e-3 - 5e-8], xl: [0], xu: [10])
run("P1 continuous, A first:", aFirst)
run("P1 continuous, B first:", bFirst)
// P1 integer: row A: 0.01 x <= 0.029999985 (spec's own example), row B: x >= 3, x integer in [0, 10]
let iA = problem([[0.01], [1]], rl: [-inf, 3], ru: [0.029999985, inf], xl: [0], xu: [10], integerColumns: [0])
let iB = problem([[1], [0.01]], rl: [3, -inf], ru: [inf, 0.029999985], xl: [0], xu: [10], integerColumns: [0])
run("P1 integer, A first:", iA)
run("P1 integer, B first:", iB)
// Same via setBounds after a propagate: the caller fixes x at 3 after A has run.
run("P1 integer, A propagated then fix(3):", iA) { p in
    _ = p.propagate(workLimit: .max)
    p.fix(column: 0, value: 3)
}

// P2: init crossing measure vs CompiledLP.boundsCross / presolve (tau*(1+|l|)).
let c2 = problem([[1]], rl: [-inf], ru: [10], xl: [1 + 1.5e-7], xu: [1])
print("P2 boundsCross says crossed:", CompiledLP.boundsCross(lower: 1 + 1.5e-7, upper: 1, tolerance: 1e-7))
run("P2 [1+1.5e-7, 1]:", c2)

// P3: contradicting sides, rl - ru in (tau, 2tau]; midpoint violates each side by < tau.
let c3 = problem([[1]], rl: [0.5 + 1.5e-7], ru: [0.5], xl: [0], xu: [1])
print("P3 boundsCross row:", CompiledLP.boundsCross(lower: 0.5 + 1.5e-7, upper: 0.5, tolerance: 1e-7))
run("P3 0.50000015 <= x <= 0.5:", c3)
// P3b: the spec's own example; boundsCross (engines' shared definition) does not call it crossed
print("P3b boundsCross row 1e7+0.5 / 1e7+0.4:", CompiledLP.boundsCross(lower: 1e7 + 0.5, upper: 1e7 + 0.4, tolerance: 1e-7))

// P3c: absolute tau row test vs the unscaled check's tau*max(1, sum|a x|): x + y <= 2e7 - 1, x,y in [1e7, 2e7]
run("P3c x + y <= 2e7 - 1:", problem([[1, 1]], rl: [-inf], ru: [2e7 - 1], xl: [1e7, 1e7], xu: [2e7, 2e7]))

// P4: init clamp keeps the lower side. [0.3+5e-8, 0.3] with 1000 x <= 300 (x = 0.3 exact for the row,
// 5e-8 under the column's lower bound).
run("P4 init, 1000x <= 300:", problem([[1000]], rl: [-inf], ru: [300], xl: [0.3 + 5e-8], xu: [0.3]))
run("P4 init, 1000x >= 300.00005:", problem([[1000]], rl: [300.00005], ru: [inf], xl: [0.3 + 5e-8], xu: [0.3]))
let unit = problem([[1000]], rl: [-inf], ru: [300], xl: [0], xu: [1])
run("P4 setBounds(0.30000005, 0.3) one call:", unit) { p in p.setBounds(column: 0, lower: 0.3 + 5e-8, upper: 0.3) }
run("P4 setBounds upper then lower:", unit) { p in
    p.setBounds(column: 0, lower: -inf, upper: 0.3)
    p.setBounds(column: 0, lower: 0.3 + 5e-8, upper: inf)
}

// P5: identity shortcut of Array ==
let nanBound = problem([[1, 1]], rl: [-inf], ru: [4], xl: [0, .nan], xu: [1, 1])
let pr = LinearPropagator(nanBound)
print("P5 lower == xl:", pr.lower == nanBound.xl, " copy == xl:", nanBound.xl.map { $0 } == nanBound.xl,
      " upper == xu:", pr.upper == nanBound.xu)
let nanUpper = problem([[1, 1]], rl: [-inf], ru: [4], xl: [0, 0], xu: [1, .nan])
let pu = LinearPropagator(nanUpper)
print("P5 nan in xu: upper == xu:", pu.upper == nanUpper.xu)

// P6: M12c with an integrality tolerance of 1.5: x integer in [0, 2e7], row x >= 2e7 + 0.2.
do {
    var t = Tolerances(); t.integrality = 1.5
    var p = LinearPropagator(problem([[1]], rl: [2e7 + 0.2], ru: [inf], xl: [0], xu: [2e7], integerColumns: [0]), tolerances: t)
    _ = p.nextRow()
    p.tighten(row: 0)
    print("P6 integrality 1.5:", p.lower, p.upper, p.queue.rows)
    // and init with integrality 1.5 loosens a given bound
    let q = LinearPropagator(problem([[1]], rl: [-inf], ru: [inf], xl: [0.2], xu: [3.2], integerColumns: [0]), tolerances: t)
    print("P6 init [0.2, 3.2] integrality 1.5 ->", q.lower, q.upper)
}
// P7: lower-side outward rounding: x integer in [0,10], row x >= 3.0000001
do {
    var p = LinearPropagator(problem([[1]], rl: [3.0000001], ru: [inf], xl: [0], xu: [10], integerColumns: [0]))
    _ = p.nextRow()
    p.tighten(row: 0)
    print("P7 lower outward:", p.lower, p.upper, "queue", p.queue.rows)
}
m12c()
do {
  let xl: [Double] = [-0.0, 5e-324, 0.0, 1e-8, .nan, 2, -.infinity, 1e300]
  let xu: [Double] = [-5e-324, -5e-324, -0.0, -1e-8, 1, .nan, -.infinity, 1e300 - 1e293]
  let q = LinearPropagator(problem([[Double](repeating: 0, count: 8)], rl: [-.infinity], ru: [.infinity], xl: xl, xu: xu))
  print("Q4 lower", q.lower.map { "\($0)" }, "upper", q.upper.map { "\($0)" }, q.upper[0].sign)
  var r = q; print("Q4 propagate", r.propagate(workLimit: .max))
}
