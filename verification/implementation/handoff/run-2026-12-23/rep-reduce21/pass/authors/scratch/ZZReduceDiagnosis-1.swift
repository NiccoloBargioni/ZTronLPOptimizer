// A diagnosis of the pass rep-reduce21 (2026-12-28). In no kit. It runs the pass loop of
// `PresolveWorkspace.runPasses` by hand, rule by rule, so that every bound that a rule writes can be held
// against a point, and with another way for rule M1 to write the end of a continuous column.

import Foundation
import Testing
@testable import ZTronLPBranchAndBound
@testable import ZTronLPCore
import ZTronLPOptimizer
import ZTronLPSimplex
import ZTronLPTestSupport

enum ZZ {
    typealias Support = ReviewMPR03Group

    static func env(_ name: String) -> String? { ProcessInfo.processInfo.environment[name] }

    /// `limit` nil: rule M1 as the package has it. Otherwise an end that is known to more than `limit` over
    /// the largest entry of its column is moved out by what it is known to.
    struct Variant: Sendable {
        var name: String
        var limit: Double?
    }

    struct Trace {
        var point: [Double]
        var say: (String) -> Void
    }

    static func m1(_ ws: inout PresolveWorkspace, _ v: Variant, _ trace: Trace?) -> String? {
        for i in 0..<ws.lp.m where ws.rowActive[i] {
            if ws.rowCount[i] == 1 { continue }
            for entry in Array(ws.entries(ofRow: i)) {
                let j = Int(entry.column)
                guard ws.columnActive[j] else { continue }
                let old = (lower: ws.xl[j], upper: ws.xu[j])
                let implied = ws.impliedBounds(column: j, row: i, coefficient: entry.value)
                var replaced = ws.tighten(row: i, column: j, coefficient: entry.value)
                if replaced > 0, let limit = v.limit, !ws.isInteger[j] {
                    let reach = max(ws.reach(ofColumn: j), ws.doubletonLoads[j]?.growth ?? 1)
                    var (lower, upper) = (ws.xl[j], ws.xu[j])
                    let threshold = 1e-3 * max(1, old.upper - old.lower)
                    var low: PresolveWorkspace.PlainEnd?
                    var high: PresolveWorkspace.PlainEnd?
                    if lower != old.lower, let end = ws.plainLowerEnds[j], end.written == lower, end.known * reach > limit {
                        lower = min(lower, (end.plain - end.known).nextDown)
                        if old.lower == -.infinity || lower - old.lower > threshold {
                            low = end
                        } else {
                            lower = old.lower
                            replaced -= 1
                        }
                        if upper > old.upper { upper = max(old.upper, lower) }
                    }
                    if upper != old.upper, let end = ws.plainUpperEnds[j], end.written == ws.xu[j], end.known * reach > limit {
                        upper = max(upper, (end.plain + end.known).nextUp)
                        if old.upper == .infinity || old.upper - upper > threshold {
                            high = end
                        } else {
                            upper = old.upper
                            replaced -= 1
                        }
                        if lower < old.lower { lower = min(old.lower, upper) }
                    }
                    if lower != ws.xl[j] || upper != ws.xu[j] { ws.setBounds(column: j, lower: lower, upper: upper) }
                    if let low { ws.notePlainEnd(low.plain, column: j, isLower: true, known: low.known) }
                    if let high { ws.notePlainEnd(high.plain, column: j, isLower: false, known: high.known) }
                }
                if replaced > 0 {
                    ws.record(nil, rule: .boundTightening, boundsTightened: replaced)
                    ws.changed = true
                }
                if let trace, ws.xl[j] != old.lower || ws.xu[j] != old.upper {
                    let p = trace.point[j]
                    let out = max(ws.xl[j] - p, p - ws.xu[j])
                    var line = "M1 row \(i) (\(ws.rl[i]), \(ws.ru[i])) entry \(entry.value) column \(j)\(ws.isInteger[j] ? " whole" : ""):"
                    line += " [\(old.lower), \(old.upper)] -> [\(ws.xl[j]), \(ws.xu[j])]"
                    line += " quotients \(implied.lower.map { "\($0)" } ?? "-") \(implied.upper.map { "\($0)" } ?? "-")"
                    line += " reach \(ws.reach(ofColumn: j))"
                    if let end = ws.plainLowerEnds[j], end.written == ws.xl[j] { line += " lower plain \(end.plain) known \(end.known)" }
                    if let end = ws.plainUpperEnds[j], end.written == ws.xu[j] { line += " upper plain \(end.plain) known \(end.known)" }
                    line += out > 0 ? " LEAVES OUT \(p) by \(out)" : " holds \(p)"
                    trace.say(line)
                }
                if ws.xl[j] > ws.xu[j], let reason = ws.normalizeBounds(j) { return reason }
            }
        }
        return nil
    }

    /// `runPasses` in mode `.reduceMILP` under `.milp`, by hand.
    static func passes(
        _ lp: CompiledLP, _ v: Variant, impliedFree: Bool, _ trace: Trace? = nil
    ) -> (ws: PresolveWorkspace, reason: String?) {
        var ws = PresolveWorkspace(lp, tolerances: .default, mode: .reduceMILP, options: .init(rules: .milp))
        ws.takesImpliedFree = impliedFree
        ws.changed = true
        var pass = 0
        typealias Rule = (name: String, run: (inout PresolveWorkspace) -> String?)
        let before: [Rule] = [
            ("fixed columns", { $0.fixedColumns() }), ("integer rows", { $0.integerRows() }),
            ("P1", { $0.activityInfeasibility() }),
        ]
        let after: [Rule] = [
            ("P2", { $0.redundantRows(); return nil }), ("P3", { $0.forcingRows(); return nil }),
            ("singleton rows", { $0.singletonRows() }), ("P4", { $0.dominatedColumns() }), ("P5", { $0.slackColumns() }),
            ("P6", { $0.freeColumnSingletons(); return nil }), ("doubleton", { $0.doubletonEquations() }),
            ("empty rows", { $0.emptyRows() }), ("empty columns", { $0.emptyColumns() }),
            (
                "P7 and P8",
                {
                    guard $0.hashingPasses < PresolveWorkspace.hashingPassLimit else { return nil }
                    $0.hashingPasses += 1
                    if let reason = $0.duplicateRows() { return reason }
                    return $0.duplicateColumns()
                }
            ),
        ]
        func look(_ name: String, _ ws: PresolveWorkspace, _ old: (xl: [Double], xu: [Double], steps: Int)) {
            guard let trace else { return }
            for j in 0..<lp.n where ws.columnActive[j] && (ws.xl[j] != old.xl[j] || ws.xu[j] != old.xu[j]) {
                let p = trace.point[j]
                let out = max(ws.xl[j] - p, p - ws.xu[j])
                var line = "\(name) column \(j): [\(old.xl[j]), \(old.xu[j])] -> [\(ws.xl[j]), \(ws.xu[j])]"
                line += out > 0 ? " LEAVES OUT \(p) by \(out)" : " holds \(p)"
                trace.say(line)
            }
            for step in ws.steps.dropFirst(old.steps) { trace.say("\(name) step \(step)") }
        }
        while ws.changed && pass < ws.maxPasses {
            ws.changed = false
            pass += 1
            trace?.say("pass \(pass)")
            for rule in before {
                let old = (ws.xl, ws.xu, ws.steps.count)
                if let reason = rule.run(&ws) { return (ws, "\(rule.name): \(reason)") }
                look(rule.name, ws, old)
            }
            if let reason = m1(&ws, v, trace) { return (ws, "M1: \(reason)") }
            for rule in after {
                let old = (ws.xl, ws.xu, ws.steps.count)
                if let reason = rule.run(&ws) { return (ws, "\(rule.name): \(reason)") }
                look(rule.name, ws, old)
            }
        }
        let old = (ws.xl, ws.xu, ws.steps.count)
        ws.handOnPlainEnds()
        look("handed on", ws, old)
        for j in 0..<lp.n where ws.columnActive[j] {
            if let reason = ws.normalizeBounds(j) { return (ws, "the last look: \(reason)") }
        }
        for i in 0..<lp.m where ws.rowActive[i] && ws.rowCount[i] == 0 {
            if let reason = ws.emptyRowViolation(i) { return (ws, "the last look: \(reason)") }
        }
        return (ws, nil)
    }

    /// `Presolve.run` in mode `.reduceMILP` under `.milp`, by hand.
    static func presolve(_ lp: CompiledLP, _ v: Variant, _ trace: Trace? = nil) -> Presolve {
        let options = Presolve.Options(rules: .milp)
        func ended(_ ws: PresolveWorkspace, _ reason: String) -> Presolve {
            trace?.say("the run ends: \(reason)")
            return Presolve.verdict(reason, of: ws, mode: .reduceMILP, options: options, stop: { false })!
        }
        var run = passes(lp, v, impliedFree: true, trace)
        if let reason = run.reason { return ended(run.ws, reason) }
        if !run.ws.impliedFreePromisesHold() {
            trace?.say("the promises of the implied free columns do not hold")
            run = passes(lp, v, impliedFree: false, trace)
            if let reason = run.reason { return ended(run.ws, reason) }
        }
        return run.ws.assemble(withCliqueTable: true)
    }

    static func same(_ a: Presolve, _ b: Presolve) -> Bool {
        "\(a.outcome)" == "\(b.outcome)" && a.columnOrigin == b.columnOrigin && a.rowOrigin == b.rowOrigin
            && a.reduced.xl == b.reduced.xl && a.reduced.xu == b.reduced.xu && a.reduced.rl == b.reduced.rl
            && a.reduced.ru == b.reduced.ru && a.reduced.c == b.reduced.c && a.reduced.c0 == b.reduced.c0
            && a.reduced.a.values == b.reduced.a.values && a.reduced.a.rowIndex == b.reduced.a.rowIndex
    }

    /// The search of the problem that `pre` leaves, without a further presolve, and its answer on `model`.
    static func search(_ model: Support.Model, _ pre: Presolve, primal: Bool) async -> (Support.Outcome, Int) {
        if case .infeasible = pre.outcome { return (Support.Outcome(status: "infeasible"), 0) }
        if pre.reduced.n == 0 {
            let point = pre.expandPrimal([])
            var outcome = Support.Outcome(status: "optimal")
            outcome.objective = model.lp.objective(at: point)
            outcome.miss = Support.miss(point, model)
            return (outcome, 0)
        }
        do {
            let answer = try await BranchAndBound(
                engine: primal ? Simplex(.primal) : Simplex(.dual), presolve: .boundsOnly,
                gap: Gap(relative: 1e-9, absolute: 1e-9), deterministic: true, presolveRules: []
            ).solve(pre.reduced, context: Support.context())
            var outcome = Support.Outcome(status: Support.word(answer.status))
            if let reduced = answer.primal {
                let point = pre.expandPrimal(reduced)
                outcome.objective = model.lp.objective(at: point)
                outcome.miss = Support.miss(point, model)
            }
            return (outcome, answer.nodesProcessed)
        } catch {
            return (Support.Outcome(status: "threw"), 0)
        }
    }

    /// The models of the findings with the point as typed.
    static func named(_ key: String) -> (model: Support.Model, point: [Double]?) {
        if key.hasPrefix("s"), let seed = UInt64(key.dropFirst()) {
            let made = ReducedEnds.behindLargeSides(seed)
            let y = made.model.xl[4]
            if seed % 2 == 0 {
                let x = (made.model.ru[0] * 1000 + 16_750).rounded() / 1000
                return (made.model, [2, 3, -1, x, y])
            }
            return (made.model, [2, -2, 2.4523809523809523, 2.8214285714285716, y])
        }
        let seed = UInt64(key) ?? 0
        let model = Support.model(seed)
        switch seed {
        case 94_423: return (model, [2, 3, -1, 0.375, 7.77e9])
        case 5_911: return (model, [2, -2, 2.4523809523809523, 2.8214285714285716, 2.5e9])
        case 78_427: return (model, [2, 1, 5, 2.25, -2, -1.5, 77_700_000])
        default: return (model, nil)
        }
    }

    static func rows(_ lp: CompiledLP) -> String {
        (0..<lp.m).map { i in
            let cells = lp.aT.range(ofColumn: i).map { "\(lp.aT.values[$0])*y\(lp.aT.rowIndex[$0])" }
            return "\(lp.rl[i]) <= \(cells.joined(separator: " + ")) <= \(lp.ru[i])"
        }.joined(separator: " ; ")
    }

    static func limits() -> [Variant] {
        (env("ZZ_LIMITS") ?? "1e-9").split(separator: ",").compactMap { text in
            Double(String(text)).map { Variant(name: String(text), limit: $0) }
        }
    }
}

@Suite struct ZZReduceDiagnosis {
    typealias Support = ReviewMPR03Group
    static let asItIs = ZZ.Variant(name: "as it is", limit: nil)

    /// Every bound that a rule writes on the models that `ZZ_NAMED` names, held against the point as typed.
    @Test func theEndsOfTheModelsNamed() async throws {
        guard let text = ZZ.env("ZZ_NAMED") else { return }
        for key in text.split(separator: ",").map(String.init) {
            let named = ZZ.named(key)
            let model = named.model
            var point = named.point
            let answer = await Support.search(model, presolve: .boundsOnly)
            if point == nil {
                point = try await BranchAndBound(
                    engine: Simplex(.dual), gap: Gap(relative: 1e-9, absolute: 1e-9), deterministic: true
                ).solve(model.lp, context: Support.context()).primal
            }
            print("@@N \(key) point \(point ?? []) misses \(point.map { Support.miss($0, model) } ?? .nan) default \(answer.text)")
            for v in [Self.asItIs] + ZZ.limits() {
                let trace = point.map { point in ZZ.Trace(point: point, say: { print("@@N \(key) (\(v.name)) \($0)") }) }
                let pre = ZZ.presolve(model.lp, v, trace)
                let r = pre.reduced
                print("@@N \(key) (\(v.name)) \(pre.outcome) \(r.n) x \(r.m) xl \(r.xl) xu \(r.xu)")
                print("@@N \(key) (\(v.name)) rows \(ZZ.rows(r))")
                if v.limit == nil {
                    let real = Presolve.run(model.lp, mode: .reduceMILP, options: .init(rules: .milp))
                    print("@@N \(key) (\(v.name)) the loop by hand leaves what the package leaves: \(ZZ.same(real, pre))")
                }
                for primal in [false, true] {
                    let (outcome, nodes) = await ZZ.search(model, pre, primal: primal)
                    var line = "@@N \(key) (\(v.name)) \(primal ? "primal" : "dual"): \(outcome.text) nodes \(nodes)"
                    if r.n > 0 {
                        let root = try await Simplex(primal ? .primal : .dual, presolve: false).solve(
                            r.relaxed(), context: Support.context())
                        line += "; the root LP \(root.status) \(root.objectiveValue.map { "\($0)" } ?? "-")"
                        line += " at \(root.primal.map { "\($0)" } ?? "-") warnings \(root.warnings)"
                    }
                    print(line)
                }
            }
            for primal in [false, true] {
                let real = await Support.search(model, presolve: .reduce, primal: primal)
                print("@@N \(key) the package behind .reduce, \(primal ? "primal" : "dual"): \(real.text)")
            }
        }
    }

    /// The 400 siblings (`ReducedEnds.behindLargeSides`) under each limit of `ZZ_LIMITS`.
    @Test func theSiblings() async {
        guard ZZ.env("ZZ_SIBLINGS") != nil else { return }
        for v in [Self.asItIs] + ZZ.limits() {
            for primal in [false, true] {
                var out = [0, 0], lost: [[UInt64]] = [[], []], off: [[UInt64]] = [[], []], worst = [0.0, 0.0], refused = 0
                for seed in 0..<UInt64(400) {
                    let made = ReducedEnds.behindLargeSides(seed)
                    let kind = Int(seed % 2)
                    let pre = ZZ.presolve(made.model.lp, v)
                    let point = ZZ.named("s\(seed)").point ?? []
                    var leaves = 0.0
                    for (k, j) in pre.columnOrigin.enumerated() {
                        leaves = max(leaves, pre.reduced.xl[k] - point[Int(j)], point[Int(j)] - pre.reduced.xu[k])
                    }
                    if leaves > 1e-9 { out[kind] += 1 }
                    worst[kind] = max(worst[kind], leaves)
                    let (outcome, _) = await ZZ.search(made.model, pre, primal: primal)
                    if outcome.status != "optimal" { lost[kind].append(seed) }
                    if !(abs(outcome.objective - made.optimum) <= made.allowance) { off[kind].append(seed) }
                    if !(outcome.miss <= 1) { refused += 1 }
                }
                var line = "@@S (\(v.name)) \(primal ? "primal" : "dual"): the box leaves the typed point out on \(out), at most by \(worst);"
                line += " not optimal \(lost.map(\.count)), off \(off.map(\.count)), refused \(refused)"
                line += " lost \(lost.map { Array($0.prefix(12)) }) off \(off.map { Array($0.prefix(12)) })"
                print(line)
            }
        }
    }

    /// The review's family: the models whose reduced problem a limit of `ZZ_LIMITS` changes, with every
    /// answer before and after. `ZZ_FAMILY`: how many seeds a part of 24 has, from `ZZ_FROM` on.
    @Test(arguments: 0..<24) func theFamily(_ part: Int) async {
        guard let text = ZZ.env("ZZ_FAMILY"), let per = Int(text) else { return }
        let from = ZZ.env("ZZ_FROM").flatMap { Int($0) } ?? 0
        var otherwise = 0
        var sizes: [String: [Int]] = [:]
        for seed in UInt64(from + part * per)..<UInt64(from + (part + 1) * per) {
            let model = Support.model(seed)
            let base = ZZ.presolve(model.lp, Self.asItIs)
            if !ZZ.same(base, Presolve.run(model.lp, mode: .reduceMILP, options: .init(rules: .milp))) { otherwise += 1 }
            var olds: (Support.Outcome, Int, Support.Outcome, Int)?
            for v in ZZ.limits() {
                let pre = ZZ.presolve(model.lp, v)
                guard !ZZ.same(base, pre) else { continue }
                sizes[v.name, default: [0, 0, 0, 0, 0]][0] += 1
                sizes[v.name]![1] += base.reduced.n
                sizes[v.name]![2] += base.reduced.m
                sizes[v.name]![3] += pre.reduced.n
                sizes[v.name]![4] += pre.reduced.m
                if olds == nil {
                    let one = await ZZ.search(model, base, primal: false)
                    let two = await ZZ.search(model, base, primal: true)
                    olds = (one.0, one.1, two.0, two.1)
                }
                let dual = await ZZ.search(model, pre, primal: false)
                let primal = await ZZ.search(model, pre, primal: true)
                let plain = await Support.search(model, presolve: .boundsOnly)
                var line = "@@F seed=\(seed) fam=\(model.family) limit=\(v.name) dual=\(olds!.0.text) -> \(dual.0.text)"
                line += " primal=\(olds!.2.text) -> \(primal.0.text) default=\(plain.text)"
                line += " nodes=\(olds!.1),\(dual.1),\(olds!.3),\(primal.1)"
                line += " size=\(base.reduced.n)x\(base.reduced.m) -> \(pre.reduced.n)x\(pre.reduced.m)"
                print(line)
            }
        }
        print("@@P part=\(part) loops that leave something else than the package: \(otherwise) sizes \(sizes)")
    }
}
