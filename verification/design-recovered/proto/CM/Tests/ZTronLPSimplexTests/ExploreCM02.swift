import Testing
import ZTronLPCore
import ZTronLPNumerics
@testable import ZTronLPSimplex
import ZTronLPTestSupport

/// A random LP built around a feasible point, with what the presolve removes: fixed columns,
/// singleton rows (some pinning a column at its own bound), empty rows and empty columns.
func presolveRichLP(seed: UInt64) -> CompiledLP {
    var g = SeededGenerator(seed: seed)
    let m = 2 + Int(seed % 7)
    let n = 2 + Int((seed / 7) % 8)
    var x0 = [Double](repeating: 0, count: n)
    var xl = [Double](repeating: 0, count: n)
    var xu = [Double](repeating: 0, count: n)
    var emptyColumn = [Bool](repeating: false, count: n)
    for j in 0..<n {
        x0[j] = Double(g.integer(in: -6...6)) / 2
        switch g.integer(in: 0...9) {
        case 0, 1: xl[j] = x0[j]; xu[j] = x0[j]
        case 2: xl[j] = -inf; xu[j] = inf
        case 3: xl[j] = x0[j] - Double(g.integer(in: 0...3)); xu[j] = inf
        case 4: xl[j] = -inf; xu[j] = x0[j] + Double(g.integer(in: 0...3))
        default: xl[j] = x0[j] - Double(g.integer(in: 0...4)); xu[j] = x0[j] + Double(g.integer(in: 0...4))
        }
        emptyColumn[j] = g.chance(0.12)
    }
    var rows = [[Double]](repeating: [Double](repeating: 0, count: n), count: m)
    for i in 0..<m {
        let shape = g.integer(in: 0...9)
        if shape == 0 { continue }
        if shape <= 3 {
            let j = g.integer(in: 0...(n - 1))
            if !emptyColumn[j] {
                rows[i][j] = Double(g.integer(in: 1...4)) * (g.chance(0.5) ? 1 : -1) * (g.chance(0.3) ? 0.5 : 1)
            }
            continue
        }
        for j in 0..<n where !emptyColumn[j] && g.chance(0.4) { rows[i][j] = Double(g.integer(in: -5...5)) }
    }
    var rl = [Double](repeating: 0, count: m)
    var ru = [Double](repeating: 0, count: m)
    for i in 0..<m {
        var s = 0.0
        for j in 0..<n { s += rows[i][j] * x0[j] }
        let slack1 = g.chance(0.4) ? 0 : Double(g.integer(in: 1...6)) / 2
        let slack2 = g.chance(0.4) ? 0 : Double(g.integer(in: 1...6)) / 2
        switch g.integer(in: 0...5) {
        case 0: rl[i] = s; ru[i] = s
        case 1, 4: rl[i] = -inf; ru[i] = s + slack1
        case 2: rl[i] = s - slack1; ru[i] = inf
        case 3: rl[i] = s - slack1; ru[i] = s + slack2
        default: rl[i] = s - slack2; ru[i] = inf
        }
    }
    var c = [Double](repeating: 0, count: n)
    for j in 0..<n { c[j] = g.chance(0.2) ? 0 : Double(g.integer(in: -5...5)) }
    for j in 0..<n {
        if c[j] > 0 && xl[j] == -inf { xl[j] = x0[j] - 3 }
        if c[j] < 0 && xu[j] == inf { xu[j] = x0[j] + 3 }
    }
    return denseLP(c: c, rows: rows, rl: rl, ru: ru, xl: xl, xu: xu)
}

/// The largest dual infeasibility of `basis` as a basis of `lp` (minimization form), from its
/// own duals `Bᵀy = c_B`, and those duals; `nil` when the basis is not m columns or singular.
func basisDualInfeasibility(_ lp: CompiledLP, _ basis: Basis) -> (worst: Double, y: [Double])? {
    let n = lp.n
    let m = lp.m
    let basic = (0..<(n + m)).filter { basis.status[$0] == .basic }
    guard basis.status.count == n + m, basic.count == m else { return nil }
    let dense = DenseMatrix(lp.a)
    var transposed = DenseMatrix(rows: m, cols: m)
    var rhs = [Double](repeating: 0, count: m)
    for (r, k) in basic.enumerated() {
        for i in 0..<m { transposed[r, i] = k < n ? dense[i, k] : (i == k - n ? -1 : 0) }
        rhs[r] = k < n ? lp.c[k] : 0
    }
    guard let y = denseSolve(transposed, rhs) else { return nil }
    let d = lp.reducedCosts(forDuals: y)
    var worst = 0.0
    for k in 0..<(n + m) {
        switch basis.status[k] {
        case .atLower: worst = Swift.max(worst, -d[k])
        case .atUpper: worst = Swift.max(worst, d[k])
        case .free: worst = Swift.max(worst, abs(d[k]))
        case .basic, .fixed: break
        }
    }
    return (worst, y)
}

@Suite struct ExploreCM02 {
    @Test func minimal() async throws {
        let lp = denseLP(c: [1], rows: [[-4]], rl: [4], ru: [inf], xl: [-1], xu: [1])
        for method in bothMethods {
            for presolve in [true, false] {
                let first = try await Simplex(method, presolve: presolve).solve(lp)
                var context = SolveContext()
                context.warmStart = .basis(first.basis)
                var line = "minimal \(method) presolve \(presolve): \(first.status) x \(first.primal ?? []) y \(first.dual ?? []) d \(first.reducedCosts ?? []) basis \(first.basis.status) own \(String(describing: basisDualInfeasibility(lp, first.basis)))"
                for warmMethod in bothMethods {
                    let warm = try await Simplex(warmMethod, presolve: false).solve(lp, context: context)
                    line += " | warm \(warmMethod): \(warm.status) it \(warm.iterations)"
                }
                print(line)
            }
        }
        let b = denseLP(
            c: [-1, 1, 2], rows: [[-1, 0, 0], [1, 1, 1], [0, 1, -1]], rl: [-inf, 1, -inf], ru: [1, inf, 0.5],
            xl: [-inf, 0, 0], xu: [-1, inf, inf])
        for method in bothMethods {
            let first = try await Simplex(method).solve(b)
            var context = SolveContext()
            context.warmStart = .basis(first.basis)
            let warm = try await Simplex(method, presolve: false).solve(b, context: context)
            print("B3-05 \(method): \(first.status) obj \(first.objectiveValue ?? .nan) x \(first.primal ?? []) basis \(first.basis.status) d \(first.reducedCosts ?? []) own \(String(describing: basisDualInfeasibility(b, first.basis))) warm it \(warm.iterations)")
        }
    }

    @Test func family() async throws {
        var optimal = 0
        var nonzero = 0
        var infeasibleBasis = 0
        var disagree = 0
        var controlNonzero = 0
        for seed in 0..<600 {
            let lp = presolveRichLP(seed: UInt64(seed))
            for method in bothMethods {
                let first = try await Simplex(method).solve(lp)
                guard first.status == .optimal else { continue }
                optimal += 1
                var context = SolveContext()
                context.warmStart = .basis(first.basis)
                let warm = try await Simplex(method, presolve: false).solve(lp, context: context)
                if warm.status != .optimal || warm.iterations != 0 {
                    nonzero += 1
                    if nonzero <= 6 { print("seed \(seed) \(method): warm \(warm.status) iterations \(warm.iterations) basis \(first.basis.status)") }
                }
                if let own = basisDualInfeasibility(lp, first.basis) {
                    if own.worst > 1e-7 { infeasibleBasis += 1 }
                    let flip: Double = lp.sense == .maximize ? -1 : 1
                    let reported = first.dual!.map { flip * $0 }
                    var gap = 0.0
                    for i in 0..<lp.m { gap = Swift.max(gap, abs(reported[i] - own.y[i])) }
                    if gap > 1e-7 { disagree += 1 }
                } else {
                    print("seed \(seed) \(method): basis not m columns or singular")
                }
                // control: the basis of a solve without presolve
                let plain = try await Simplex(method, presolve: false).solve(lp)
                if plain.status == .optimal {
                    var control = SolveContext()
                    control.warmStart = .basis(plain.basis)
                    let again = try await Simplex(method, presolve: false).solve(lp, context: control)
                    if again.iterations != 0 { controlNonzero += 1 }
                }
            }
        }
        print("family: optimal \(optimal) nonzero-pivot \(nonzero) dual-infeasible basis \(infeasibleBasis) disagree with duals \(disagree) control nonzero \(controlNonzero)")
    }
}
