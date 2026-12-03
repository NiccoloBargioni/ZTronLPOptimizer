@testable import ZTronLPCore

struct LCG { var s: UInt64; mutating func next() -> UInt64 { s = s &* 6364136223846793005 &+ 1442695040888963407; return s >> 33 }
  mutating func int(_ n: Int) -> Int { Int(next() % UInt64(n)) } }

func fuzzIntegerClamp(trials: Int) {
    var g = LCG(s: 12345)
    var diffs = 0, hidden = 0, falseInf = 0, kinds = 0
    let coefs: [Double] = [1, 2, 3, -1, -2, 0.5, 0.25, 4]
    for _ in 0..<trials {
        let n = 2 + g.int(2), m = 1 + g.int(3)
        let base = [2e7, 3e7, 1e8, 5e6][g.int(4)]
        var xl = [Double](), xu = [Double]()
        for _ in 0..<n { let lo = base + Double(g.int(6)); xl.append(lo); xu.append(lo + Double(g.int(4))) }
        var rows = [[Double]](), rl = [Double](), ru = [Double]()
        for _ in 0..<m {
            var r = [Double](); for _ in 0..<n { r.append(g.int(3) == 0 ? 0 : coefs[g.int(coefs.count)]) }
            // activity at a random point, then sides around it
            var act = 0.0; for j in 0..<n { act += r[j] * (xl[j] + Double(g.int(Int(xu[j] - xl[j]) + 1))) }
            let kind = g.int(3)
            let off = Double(g.int(7) - 3) * 0.5
            if kind == 0 { rl.append(-.infinity); ru.append(act + off) }
            else if kind == 1 { rl.append(act + off); ru.append(.infinity) }
            else { rl.append(act + off); ru.append(act + off) }
            rows.append(r)
        }
        let lp = problem(rows, rl: rl, ru: ru, xl: xl, xu: xu, integerColumns: (0..<n).map { Int32($0) })
        var a = LinearPropagator(lp); var b = LinearPropagatorV(lp)
        let ra = a.propagate(workLimit: 1_000_000), rb = b.propagate(workLimit: 1_000_000)
        // brute force: any integer point in the box with every row within 1e-7 absolute
        var feasible = false
        var idx = [Int](repeating: 0, count: n)
        outer: while true {
            var ok = true
            for i in 0..<m {
                var act = 0.0; for j in 0..<n { act += rows[i][j] * (xl[j] + Double(idx[j])) }
                if act < rl[i] - 1e-7 || act > ru[i] + 1e-7 { ok = false; break }
            }
            if ok { feasible = true; break }
            var k = 0
            while k < n { idx[k] += 1; if xl[k] + Double(idx[k]) <= xu[k] { break }; idx[k] = 0; k += 1 }
            if k == n { break outer }
        }
        if case .infeasible = ra, feasible { falseInf += 1; if falseInf <= 3 { print("FALSE INFEASIBLE", rows, rl, ru, xl, xu, ra) } }
        if "\(ra)" != "\(rb)" {
            diffs += 1
            let ka = "\(ra)".prefix(5), kb = "\(rb)".prefix(5)
            if ka != kb { kinds += 1; if kinds <= 3 { print("KIND DIFF", rows, rl, ru, xl, xu, ra, rb, feasible) } }
            if ra == .consistent && !feasible { hidden += 1; if hidden <= 3 { print("HIDDEN", rows, rl, ru, xl, xu, ra, rb, a.lower, a.upper) } }
        }
    }
    print("fuzz trials", trials, "kind diffs", kinds, "orig!=variant", diffs, "hidden by clamp", hidden, "false infeasible (orig)", falseInf)
}
