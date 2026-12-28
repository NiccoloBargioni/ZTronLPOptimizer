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
    /// the largest entry of its column is moved out: by what it is known to (`factor` nil), or by `factor`
    /// times half a unit in the last place of every number of the row that was rounded, and what the bounds
    /// of the other columns may still lie inside by. `carries`: an inner noted end survives the bound that a
    /// singleton row writes. Text: "1e-9", "1e-9:1", "1e-9:2:c".
    struct Variant: Sendable {
        var name: String
        var limit: Double?
        var factor: Double?
        var carries = false
    }

    /// What a bound of a column may still lie inside the end that the numbers give by, for the bound `written`.
    struct Short { var written: Double; var by: Double }
    struct Shorts { var lower: [Int: Short] = [:]; var upper: [Int: Short] = [:] }

    static func half(_ x: Double) -> Double { PresolveWorkspace.isStoredExactly(x) ? 0 : 0.5 * x.ulp }

    /// Half a unit in the last place of every rounded number behind the end, and the shorts, in the units of the row.
    static func tight(
        _ ws: PresolveWorkspace, row i: Int, column j: Int, coefficient a: Double, isLower: Bool, value: Double, shorts: Shorts,
        factor: Double
    ) -> Double {
        let fromUpperSide = (a > 0) != isLower
        var sum = 0.0, inherited = 0.0
        var left = true
        for entry in Array(ws.entries(ofRow: i)) where ws.columnActive[Int(entry.column)] {
            let k = Int(entry.column)
            if left, k == j, entry.value == a { left = false; continue }
            let b = entry.value
            let atLower = (b > 0) == fromUpperSide
            let v = atLower ? ws.xl[k] : ws.xu[k]
            guard v.isFinite else { return .infinity }
            sum += half(b) * abs(v) + abs(b) * half(v)
            if let short = atLower ? shorts.lower[k] : shorts.upper[k], short.written == v { inherited += abs(b) * short.by }
        }
        sum += half(a) * abs(value)
        let side = fromUpperSide ? ws.ru[i] : ws.rl[i]
        let isAsGiven = side == (fromUpperSide ? ws.lp.ru[i] : ws.lp.rl[i])
        sum += isAsGiven ? half(side) : ws.cancellationRounding(row: i, side: fromUpperSide ? .upper : .lower)
        return (factor * sum + inherited) * (1 + 0x1p-40)
    }

    struct Trace {
        var point: [Double]
        var say: (String) -> Void
    }

    static func m1(_ ws: inout PresolveWorkspace, _ v: Variant, _ shorts: inout Shorts, _ trace: Trace?) -> String? {
        for i in 0..<ws.lp.m where ws.rowActive[i] {
            if ws.rowCount[i] == 1 { continue }
            for entry in Array(ws.entries(ofRow: i)) {
                let j = Int(entry.column)
                let a = entry.value
                guard ws.columnActive[j] else { continue }
                let old = (lower: ws.xl[j], upper: ws.xu[j])
                let implied = ws.impliedBounds(column: j, row: i, coefficient: a)
                // The ends moved out, before a bound of the column is written.
                var out: (lower: Double?, upper: Double?) = (nil, nil)
                var room = (lower: 0.0, upper: 0.0)
                if v.limit != nil, let factor = v.factor, !ws.isInteger[j] {
                    if let value = implied.lower, value.isFinite, ws.improves(value, column: j, isLower: true) {
                        room.lower = tight(ws, row: i, column: j, coefficient: a, isLower: true, value: value, shorts: shorts, factor: factor)
                        out.lower = ws.outwardEnd(value, isLower: true, row: i, column: j, coefficient: a, doubt: room.lower)
                    }
                    if let value = implied.upper, value.isFinite, ws.improves(value, column: j, isLower: false) {
                        room.upper = tight(ws, row: i, column: j, coefficient: a, isLower: false, value: value, shorts: shorts, factor: factor)
                        out.upper = ws.outwardEnd(value, isLower: false, row: i, column: j, coefficient: a, doubt: room.upper)
                    }
                }
                var replaced = ws.tighten(row: i, column: j, coefficient: a)
                if replaced > 0, let limit = v.limit, !ws.isInteger[j] {
                    let reach = max(ws.reach(ofColumn: j), ws.doubletonLoads[j]?.growth ?? 1)
                    var (lower, upper) = (ws.xl[j], ws.xu[j])
                    let threshold = 1e-3 * max(1, old.upper - old.lower)
                    var low: PresolveWorkspace.PlainEnd?
                    var high: PresolveWorkspace.PlainEnd?
                    var fine = (lower: false, upper: false)
                    if lower != old.lower, let end = ws.plainLowerEnds[j], end.written == lower {
                        if end.known * reach > limit {
                            lower = min(lower, out.lower ?? (end.plain - end.known).nextDown)
                            if old.lower == -.infinity || lower - old.lower > threshold {
                                low = end
                            } else {
                                lower = old.lower
                                replaced -= 1
                            }
                            if upper > old.upper { upper = max(old.upper, lower) }
                        } else {
                            fine.lower = true
                        }
                    }
                    if upper != old.upper, let end = ws.plainUpperEnds[j], end.written == ws.xu[j] {
                        if end.known * reach > limit {
                            upper = max(upper, out.upper ?? (end.plain + end.known).nextUp)
                            if old.upper == .infinity || old.upper - upper > threshold {
                                high = end
                            } else {
                                upper = old.upper
                                replaced -= 1
                            }
                            if lower < old.lower { lower = min(old.lower, upper) }
                        } else {
                            fine.upper = true
                        }
                    }
                    if lower != ws.xl[j] || upper != ws.xu[j] { ws.setBounds(column: j, lower: lower, upper: upper) }
                    if let low { ws.notePlainEnd(low.plain, column: j, isLower: true, known: low.known) }
                    if let high { ws.notePlainEnd(high.plain, column: j, isLower: false, known: high.known) }
                    if fine.lower { shorts.lower[j] = Short(written: ws.xl[j], by: room.lower / abs(a)) }
                    if fine.upper { shorts.upper[j] = Short(written: ws.xu[j], by: room.upper / abs(a)) }
                }
                if replaced > 0 {
                    ws.record(nil, rule: .boundTightening, boundsTightened: replaced)
                    ws.changed = true
                }
                if let trace, ws.xl[j] != old.lower || ws.xu[j] != old.upper {
                    let p = trace.point[j]
                    let out = max(ws.xl[j] - p, p - ws.xu[j])
                    var line = "M1 row \(i) (\(ws.rl[i]), \(ws.ru[i])) entry \(a) column \(j)\(ws.isInteger[j] ? " whole" : ""):"
                    line += " [\(old.lower), \(old.upper)] -> [\(ws.xl[j]), \(ws.xu[j])]"
                    line += " quotients \(implied.lower.map { "\($0)" } ?? "-") \(implied.upper.map { "\($0)" } ?? "-")"
                    line += " reach \(ws.reach(ofColumn: j))"
                    if let end = ws.plainLowerEnds[j], end.written == ws.xl[j] { line += " lower plain \(end.plain) known \(end.known)" }
                    if let end = ws.plainUpperEnds[j], end.written == ws.xu[j] { line += " upper plain \(end.plain) known \(end.known)" }
                    line += " room \(room.lower / abs(a)) \(room.upper / abs(a))"
                    line += out > 0 ? " LEAVES OUT \(p) by \(out)" : " holds \(p)"
                    trace.say(line)
                }
                if ws.xl[j] > ws.xu[j], let reason = ws.normalizeBounds(j) { return reason }
            }
        }
        return nil
    }

    /// The rule for singleton rows, with the inner noted ends of before put back behind the bounds it wrote.
    static func singletonRows(_ ws: inout PresolveWorkspace, carries: Bool) -> String? {
        guard carries else { return ws.singletonRows() }
        let old = (lower: ws.plainLowerEnds, upper: ws.plainUpperEnds, xl: ws.xl, xu: ws.xu)
        if let reason = ws.singletonRows() { return reason }
        for (j, end) in old.lower where end.written == old.xl[j] && ws.xl[j] > old.xl[j] && ws.columnActive[j] {
            if end.plain >= ws.xl[j] && end.plain <= ws.xu[j] {
                ws.notePlainEnd(end.plain, column: j, isLower: true, known: end.known)
            }
        }
        for (j, end) in old.upper where end.written == old.xu[j] && ws.xu[j] < old.xu[j] && ws.columnActive[j] {
            if end.plain <= ws.xu[j] && end.plain >= ws.xl[j] {
                ws.notePlainEnd(end.plain, column: j, isLower: false, known: end.known)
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
        var shorts = Shorts()
        let carries = v.carries
        typealias Rule = (name: String, run: (inout PresolveWorkspace) -> String?)
        let before: [Rule] = [
            ("fixed columns", { $0.fixedColumns() }), ("integer rows", { $0.integerRows() }),
            ("P1", { $0.activityInfeasibility() }),
        ]
        let after: [Rule] = [
            ("P2", { $0.redundantRows(); return nil }), ("P3", { $0.forcingRows(); return nil }),
            ("singleton rows", { singletonRows(&$0, carries: carries) }), ("P4", { $0.dominatedColumns() }), ("P5", { $0.slackColumns() }),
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
            if let reason = m1(&ws, v, &shorts, trace) { return (ws, "M1: \(reason)") }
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
        func word(_ pre: Presolve) -> String {
            if case .infeasible = pre.outcome { return "infeasible" }
            return "\(pre.outcome)"
        }
        return word(a) == word(b) && a.columnOrigin == b.columnOrigin && a.rowOrigin == b.rowOrigin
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
            let parts = text.split(separator: ":").map(String.init)
            guard let limit = parts.first.flatMap({ Double($0) }) else { return nil }
            let factor = parts.count > 1 ? Double(parts[1]) : nil
            return Variant(name: String(text), limit: limit, factor: factor, carries: parts.contains("c"))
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
            if point == nil { point = [Double](repeating: 0, count: model.n) }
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
        for primal in [false, true] {
            var lost = [0, 0], off = [0, 0]
            for seed in 0..<UInt64(400) {
                let made = ReducedEnds.behindLargeSides(seed)
                let answer = await Support.search(made.model, presolve: .boundsOnly, primal: primal)
                if answer.status != "optimal" { lost[Int(seed % 2)] += 1 }
                if !(abs(answer.objective - made.optimum) <= made.allowance) { off[Int(seed % 2)] += 1 }
            }
            print("@@S (default search) \(primal ? "primal" : "dual"): not optimal \(lost), off \(off)")
        }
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

    /// Siblings that the findings do not have: x4 of 94423 fixed by its own bounds (its rows are left with one
    /// column), its equation as an inequality either way, and x6 of 78427 fixed.
    @Test func theOtherSiblings() async {
        guard ZZ.env("ZZ_OTHERS") != nil else { return }
        for kind in ["x4 fixed", "at least", "at most", "78427", "78427 fixed", "58531", "forcing"] {
            var said: [String] = []
            for way in ["reduce dual", "reduce primal", "default dual", "default primal"] {
                var lost: [String: Int] = [:], off = 0, miss = 0, first: [String] = []
                for seed in 0..<UInt64(200) {
                    var made =
                        kind == "forcing" ? OpenEnds.behindAForcingRow(seed) : kind == "58531"
                        ? OpenEnds.pinned(seed)
                        : kind.hasPrefix("78427") ? OpenEnds.behindAnEquation(seed) : OpenEnds.behindLargeSides(2 * seed)
                    let n = made.model.n - 1
                    switch kind {
                    case "x4 fixed", "78427 fixed": (made.model.xl[n], made.model.xu[n]) = (made.point[n], made.point[n])
                    case "at least": made.model.ru[3] = .infinity
                    case "at most": made.model.rl[3] = -.infinity
                    default: break
                    }
                    let answer = await Support.search(
                        made.model, presolve: way.hasPrefix("reduce") ? .reduce : .boundsOnly, primal: way.hasSuffix("primal"))
                    let isOff = !(abs(answer.objective - made.optimum) <= made.allowance)
                    if answer.status != "optimal" { lost[answer.status, default: 0] += 1 }
                    if isOff { off += 1 }
                    if !(answer.miss <= 1) { miss += 1 }
                    if answer.status != "optimal" || isOff, first.count < 3 { first.append("\(seed): \(answer.text) for \(made.optimum)") }
                }
                said.append("\(way): \(lost) off \(off) refused \(miss) \(first)")
            }
            for line in said { print("@@O \(kind) \(line)") }
        }
    }

    /// The review's family: the models whose reduced problem a limit of `ZZ_LIMITS` changes, with every
    /// answer before and after. `ZZ_FAMILY`: how many seeds a part of 24 has, from `ZZ_FROM` on.
    @Test(arguments: 0..<24) func theFamily(_ part: Int) async {
        guard let text = ZZ.env("ZZ_FAMILY"), let per = Int(text) else { return }
        let from = ZZ.env("ZZ_FROM").flatMap { Int($0) } ?? 0
        var otherwise = 0
        var all = [0, 0, 0]
        var sizes: [String: [Int]] = [:]
        for seed in UInt64(from + part * per)..<UInt64(from + (part + 1) * per) {
            let model = Support.model(seed)
            let base = ZZ.presolve(model.lp, Self.asItIs)
            if !ZZ.same(base, Presolve.run(model.lp, mode: .reduceMILP, options: .init(rules: .milp))) { otherwise += 1 }
            var olds: (Support.Outcome, Int, Support.Outcome, Int)?
            all[0] += 1
            all[1] += base.reduced.n
            all[2] += base.reduced.m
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
        print("@@P part=\(part) loops that leave something else than the package: \(otherwise) all \(all) sizes \(sizes)")
    }
}
