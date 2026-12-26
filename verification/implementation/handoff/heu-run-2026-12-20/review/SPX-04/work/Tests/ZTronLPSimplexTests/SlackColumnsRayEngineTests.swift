// Rule P5 (slack column singletons, PRE-10) through the simplex: the rays. Fix cycle of
// PRE-10 (2026-12-12), defect B: a removed slack was given the direction 0 in a primal ray,
// so `min −x`, `x − s = 0`, x, s ≥ 0 came back unbounded along (1, 0), which breaks the
// row. The primal rays are judged by `CompiledLP.rayCheck` and the dual rays by
// `CompiledLP.farkasCheck`, both on the problem as given. Each family is run with the rule
// switched on by its option (the reduced problem solved by the simplex without presolve and
// the ray expanded by the presolve), and through `Simplex.solve` with the default presolve,
// which judges the rule once it is among the default rules (PRE-10.6).

import Testing
import ZTronLPCore
@testable import ZTronLPSimplex

@Suite struct SlackColumnsRayEngineTests {
    typealias Generator = SlackColumnsBasisEngineTests.Generator

    static let ruleSets: [(String, Presolve.Options)] = [
        ("P5", Presolve.Options(rules: [.slackColumns])),
        ("all+P5", Presolve.Options(rules: Presolve.Options.Rules.all.union(.slackColumns))),
    ]

    /// A problem that is feasible and unbounded, by construction: 2 to 4 columns x ≥ 0
    /// without an upper bound; the direction d with d_0 = 1 and the others 0 or 1; the costs
    /// −5 on x_0 and 0 or 1 on the others, so the slope cᵀd is at most −5 + 3 = −2. Every
    /// row (1 to 3 of them: an equation, a range, `≥` or `≤`) has one slack, whose entry is
    /// of either sign. Where the row's direction ρ = (A·d)_i leaves a finite bound of the
    /// row, the slack has no bound on the side it must move to (t = −ρ/a), so that (d, t) is
    /// a ray; its other bound, and both bounds where the row keeps ρ, are finite or not at
    /// random. The row's bounds are placed around the activity of a point inside every
    /// column's bounds, so the problem is feasible.
    static func unbounded(_ seed: UInt64) -> CompiledLP {
        var g = Generator(seed)
        let k = 2 + Int(g.next() % 3)
        let m = 1 + Int(g.next() % 3)
        var c: [Double] = [-5], d: [Double] = [1], inside: [Double] = [Double(g.next() % 4)]
        for _ in 1..<k {
            c.append(Double(g.next() % 2)); d.append(Double(g.next() % 2)); inside.append(Double(g.next() % 4))
        }
        var xl = [Double](repeating: 0, count: k), xu = [Double](repeating: .infinity, count: k)
        var rows: [[Double]] = (0..<m).map { _ in (0..<k).map { _ in g.pick([0, 1, -1, 2, 0.5]) } }
        var rl: [Double] = [], ru: [Double] = []
        for i in 0..<m {
            var rho = 0.0, activity = 0.0
            for j in 0..<k { rho += rows[i][j] * d[j]; activity += rows[i][j] * inside[j] }
            let a: Double = g.pick([1, -1, 2.5, -0.5])
            let kind = g.next() % 4                       // 0 equation, 1 range, 2 ≥, 3 ≤
            let hasLower = kind != 3, hasUpper = kind != 2
            // The side the slack must be free on, if any: t = −ρ/a.
            let mustMove = (hasUpper && rho > 0) || (hasLower && rho < 0)
            let t = mustMove ? -rho / a : 0
            var lower: Double = g.next() % 2 == 0 ? Double(g.next() % 3) - 2 : -.infinity
            var upper: Double = g.next() % 2 == 0 ? (lower.isFinite ? lower : 0) + 1 + Double(g.next() % 3) : .infinity
            if t > 0 { upper = .infinity }
            if t < 0 { lower = -.infinity }
            let value = lower.isFinite ? (upper.isFinite ? (lower + upper) / 2 : lower + 1) : (upper.isFinite ? upper - 1 : 0)
            for r in 0..<m { rows[r].append(r == i ? a : 0) }
            c.append(0); xl.append(lower); xu.append(upper)
            let whole = activity + a * value
            switch kind {
            case 0: rl.append(whole); ru.append(whole)
            case 1: rl.append(whole - 1); ru.append(whole + 2)
            case 2: rl.append(whole - 1); ru.append(.infinity)
            default: rl.append(-.infinity); ru.append(whole + 1)
            }
        }
        return denseLP(c: c, rows: rows, rl: rl, ru: ru, xl: xl, xu: xu)
    }

    /// A problem with no feasible point, by construction: 2 to 4 columns in [0, 5], one
    /// vector a over them, and two rows that ask of a·x more than they allow of it,
    ///
    ///     r0:  a·x + α0·s0 ≥ L,   α0·s0 in [0, |α0|·u0]:    a·x ≥ L − |α0|·u0 = mid + gap
    ///     r1:  a·x + α1·s1 ≤ U,   α1·s1 in [−|α1|·u1, 0]:   a·x ≤ U + |α1|·u1 = mid
    ///
    /// with gap 1, 2 or 5 and mid the value of a·x at a point of the box. Each row is
    /// one-sided or a range with its other side 50 away. Without their slacks' ranges the
    /// rows do not contradict each other; with the rows widened they do.
    static func infeasible(_ seed: UInt64) -> CompiledLP {
        var g = Generator(seed)
        let k = 2 + Int(g.next() % 3)
        var a: [Double] = [], c: [Double] = [], mid = 0.0
        for _ in 0..<k {
            a.append(g.pick([1, -1, 2, 0.5])); c.append(g.pick([-2, -1, 1, 3]))
            mid += a.last! * Double(1 + g.next() % 4)
        }
        let alpha0: Double = g.pick([1, -1, 2.5, -0.5]), alpha1: Double = g.pick([1, -1, 2.5, -0.5])
        let u0: Double = g.pick([1, 2, 4]), u1: Double = g.pick([1, 3])
        let gap: Double = g.pick([1, 2, 5])
        let lower = mid + gap + abs(alpha0) * u0
        let upper = mid - abs(alpha1) * u1
        let rl = [lower, g.next() % 2 == 0 ? -.infinity : upper - 50]
        let ru = [g.next() % 2 == 0 ? .infinity : lower + 50, upper]
        return denseLP(
            c: c + [0, 0], rows: [a + [alpha0, 0], a + [0, alpha1]], rl: rl, ru: ru,
            xl: [Double](repeating: 0, count: k) + [alpha0 > 0 ? 0 : -u0, alpha1 > 0 ? -u1 : 0],
            xu: [Double](repeating: 5, count: k) + [alpha0 > 0 ? u0 : 0, alpha1 > 0 ? 0 : u1])
    }

    /// 300 unbounded problems, each rule set, each method. The reduced problem is solved
    /// without presolve. Where the engine answers unbounded, its ray is expanded by
    /// `expandPrimalRay`; where the presolve recorded an improving column and the engine
    /// found the rest feasible, the ray is `unboundedColumnRay()`, as in `Simplex.solve`.
    /// Every such ray passes `rayCheck` on the problem as given, every problem yields one
    /// (the family is unbounded by construction), and in some of them a removed slack moves
    /// (the family is built so that it has to).
    @Test(arguments: [Simplex.Method.dual, .primal])
    func aRayOfAnUnboundedProblemWithSlacksIsARayOfTheProblemAsGiven(_ method: Simplex.Method) async throws {
        for (name, options) in Self.ruleSets {
            var engineRays = 0, ownRays = 0, refused = 0, none = 0, withMovingSlack = 0, worst = 0.0
            var first = ""
            for seed in UInt64(0)..<300 {
                let lp = Self.unbounded(seed)
                let pre = Presolve.run(lp, options: options)
                var rays: [[Double]] = []
                switch pre.outcome {
                case .solved:
                    if let own = pre.unboundedColumnRay() { rays.append(own); ownRays += 1 }
                case .reduced:
                    let analysis = try await Simplex(method, presolve: false).solve(pre.reduced)
                    if analysis.status == .unbounded, let ray = analysis.primalRay {
                        rays.append(pre.expandPrimalRay(ray)); engineRays += 1
                    }
                    if analysis.status == .unbounded || analysis.status == .optimal, let own = pre.unboundedColumnRay() {
                        rays.append(own); ownRays += 1
                    }
                default: break
                }
                if rays.isEmpty {
                    none += 1
                    if first.isEmpty { first = "seed \(seed): no ray, presolve \(pre.outcome)" }
                }
                let kept = Set(pre.columnOrigin.map { Int($0) })
                for ray in rays {
                    if (0..<lp.n).contains(where: { !kept.contains($0) && lp.c[$0] == 0 && ray[$0] != 0 }) { withMovingSlack += 1 }
                    if let excess = lp.rayCheck(ray) {
                        refused += 1
                        if first.isEmpty { first = "seed \(seed): ray \(ray) refused, excess \(excess)" }
                    }
                    worst = max(worst, lp.rayCheck(ray, tolerance: 0) ?? 0)
                }
            }
            let summary =
                "\(method) \(name): rays of the engine \(engineRays), of the presolve \(ownRays), refused \(refused), problems without a ray \(none), rays in which a removed slack moves \(withMovingSlack), worst excess at tolerance 0 \(worst); first: \(first)"
            #expect(none == 0, "\(summary)")
            #expect(refused == 0, "\(summary)")
            #expect(withMovingSlack > 0, "\(summary)")
        }
    }

    /// The same 300 problems through `Simplex.solve` with the default presolve: the answer
    /// is "unbounded" and its ray passes `rayCheck` on the problem as given.
    @Test(arguments: [Simplex.Method.dual, .primal])
    func theSimplexReturnsARayOfTheProblemAsGiven(_ method: Simplex.Method) async throws {
        var refused = 0, notUnbounded = 0, first = ""
        for seed in UInt64(0)..<300 {
            let lp = Self.unbounded(seed)
            let analysis = try await Simplex(method).solve(lp)
            guard analysis.status == .unbounded, let ray = analysis.primalRay else {
                notUnbounded += 1
                if first.isEmpty { first = "seed \(seed): \(analysis.status)" }
                continue
            }
            if let excess = lp.rayCheck(ray) {
                refused += 1
                if first.isEmpty { first = "seed \(seed): ray \(ray) refused, excess \(excess)" }
            }
        }
        let summary = "\(method): refused \(refused), not unbounded \(notUnbounded); first: \(first)"
        #expect(notUnbounded == 0, "\(summary)")
        #expect(refused == 0, "\(summary)")
    }

    /// The model the defect was found on, through the engine: `min −x`, `x − s = 0`,
    /// x, s ≥ 0. Unbounded along (1, 1) and its positive multiples; (1, 0) breaks the row.
    @Test(arguments: [Simplex.Method.dual, .primal])
    func theSlackOfAnEquationMovesWithTheColumnThatImprovesForever(_ method: Simplex.Method) async throws {
        let lp = denseLP(c: [-1, 0], rows: [[1, -1]], rl: [0], ru: [0], xl: [0, 0], xu: [inf, inf])
        #expect(lp.rayCheck([1, 1]) == nil && lp.rayCheck([1, 0]) == 1)
        let analysis = try await Simplex(method).solve(lp)
        #expect(analysis.status == .unbounded)
        let ray = try #require(analysis.primalRay)
        #expect(lp.rayCheck(ray) == nil, "ray \(ray)")
        #expect(ray.count == 2 && ray[0] > 0 && ray[1] == ray[0], "ray \(ray)")
    }

    /// 300 infeasible problems, each rule set, each method: where the presolve leaves a
    /// reduced problem, the engine calls it infeasible with a dual ray, and that ray,
    /// expanded by `expandDual(_:objective:)` with the same multipliers
    /// (`slack_farkas_pos`, `slack_farkas_neg` in `SlackColumns.lean`), certifies on the
    /// problem as given. Through `Simplex.solve` with the default presolve the answer is
    /// "infeasible" with a ray that certifies. Some problem of the family reaches the engine
    /// with the rule alone (it makes no verdict of its own on these rows).
    @Test(arguments: [Simplex.Method.dual, .primal])
    func aDualRayOfAProblemWithSlacksCertifiesOnTheProblemAsGiven(_ method: Simplex.Method) async throws {
        for (name, options) in Self.ruleSets {
            var certified = 0, notCertified = 0, verdictsOfThePresolve = 0, first = ""
            for seed in UInt64(0)..<300 {
                let lp = Self.infeasible(seed)
                let pre = Presolve.run(lp, options: options)
                guard case .reduced = pre.outcome else {
                    verdictsOfThePresolve += 1
                    continue
                }
                let analysis = try await Simplex(method, presolve: false).solve(pre.reduced)
                guard analysis.status == .infeasible, let ray = analysis.dualRay,
                    lp.farkasCheck(pre.expandDual(ray, objective: false)).certifies
                else {
                    notCertified += 1
                    if first.isEmpty { first = "seed \(seed): \(analysis.status), ray \(String(describing: analysis.dualRay))" }
                    continue
                }
                certified += 1
            }
            let summary =
                "\(method) \(name): certified \(certified), not certified \(notCertified), verdicts of the presolve itself \(verdictsOfThePresolve); first: \(first)"
            #expect(notCertified == 0, "\(summary)")
            if name == "P5" { #expect(certified > 0, "\(summary)") }
        }
        var wrong = 0, first = ""
        for seed in UInt64(0)..<300 {
            let lp = Self.infeasible(seed)
            let analysis = try await Simplex(method).solve(lp)
            guard analysis.status == .infeasible, let ray = analysis.dualRay, lp.farkasCheck(ray).certifies else {
                wrong += 1
                if first.isEmpty { first = "seed \(seed): \(analysis.status), ray \(String(describing: analysis.dualRay))" }
                continue
            }
        }
        #expect(wrong == 0, "\(method), default presolve: \(wrong) answers without a certificate; first: \(first)")
    }
}
