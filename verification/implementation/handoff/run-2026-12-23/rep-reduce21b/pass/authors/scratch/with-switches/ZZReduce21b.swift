// Diagnosis of the pass rep-reduce21b (2026-12-28); in no kit.

import Foundation
import Testing
@testable import ZTronLPBranchAndBound
@testable import ZTronLPCore
import ZTronLPOptimizer
import ZTronLPSimplex
import ZTronLPTestSupport

enum ZZ21b {
    typealias Support = ReviewMPR03Group

    static func full(_ model: Support.Model, presolve: MILPPresolve, primal: Bool) async -> String {
        do {
            let a = try await BranchAndBound(
                engine: primal ? Simplex(.primal) : Simplex(.dual), presolve: presolve,
                gap: Gap(relative: 1e-9, absolute: 1e-9), deterministic: true
            ).solve(model.lp, context: Support.context())
            let j = Support.judged(a.status, a.objectiveValue, a.primal, nil, model)
            let again = a.warnings.filter { $0.contains("once more") }.count
            let dropped = a.warnings.filter { $0.contains("dropped") }.count
            var word = j.status
            let taken = a.warnings.contains { $0.contains("and this is the answer of that run") } ? "S"
                : a.warnings.contains { $0.contains("this is the answer of the first") } ? "F"
                : a.warnings.contains { $0.contains("the bound of the second shows") } ? "P" : "-"
            let from = a.warnings.first { $0.contains("the search ended without a proof (") }.flatMap { text -> String? in
                guard let start = text.range(of: "without a proof ("), let end = text.range(of: "); it ran once more") else { return nil }
                return text[start.upperBound..<end.lowerBound].replacingOccurrences(of: " ", with: "_")
                    .replacingOccurrences(of: ",", with: ";")
            } ?? "-"
            if case .feasible(let reason) = a.status { word += ":\(reason)" }
            if case .noSolution(let reason) = a.status { word += ":\(reason)" }
            return "\(word),\(j.objective),\(j.miss),\(a.bound.map { "\($0)" } ?? "nil"),\(a.nodesProcessed),\(again),\(dropped),\(taken),\(from)"
        } catch { return "threw,nan,nan,nil,0,0,0,-,-" }
    }

    /// Whether the presolve of the search sets the note.
    static func note(_ model: Support.Model) -> Bool {
        let tolerances = Simplex(.dual).tolerances
        return Presolve.run(
            model.lp.withSidesAsRead(feasibility: tolerances.primalFeasibility), tolerances: tolerances, mode: .reduceMILP,
            options: .init(rules: .milp)
        ).restsOnCoarseEnds
    }
}

@Suite("ZZ diagnosis 21b")
struct ZZReduce21b {
    typealias Support = ReviewMPR03Group

    @Test(arguments: 0..<24) func zzTheFamilyBehindReduce(_ part: Int) async {
        guard let per = Support.environment("ZZ_PER") else { return }
        let from = Support.environment("ZZ_FROM") ?? 0
        for seed in UInt64(from + part * per)..<UInt64(from + (part + 1) * per) {
            let model = Support.model(seed)
            let dual = await ZZ21b.full(model, presolve: .reduce, primal: false)
            let primal = await ZZ21b.full(model, presolve: .reduce, primal: true)
            let note = Support.environment("ZZ_NOTE") == nil ? "" : " note=\(ZZ21b.note(model) ? 1 : 0)"
            print("@@Q seed=\(seed) dual=\(dual) primal=\(primal)\(note)")
        }
    }

    /// The siblings: behind .reduce and by the default search, through either engine, against the typed optimum.
    @Test func zzTheSiblings() async {
        guard Support.environment("ZZ_SIBLINGS") != nil else { return }
        for kind in ["94423", "5911", "78427", "atLeast", "58531", "forcing"] {
            for primal in [false, true] {
                var words: [String: Int] = [:], lists: [String: [UInt64]] = [:]
                for seed in 0..<UInt64(200) {
                    let model: Support.Model
                    let optimum: Double, allowance: Double
                    switch kind {
                    case "94423", "5911":
                        let made = ReducedEnds.behindLargeSides(2 * seed + (kind == "5911" ? 1 : 0))
                        (model, optimum, allowance) = (made.model, made.optimum, made.allowance)
                    case "atLeast":
                        var made = ReducedEnds.behindLargeSides(2 * seed)
                        made.model.ru[3] = .infinity
                        (model, optimum, allowance) = (made.model, made.optimum, made.allowance)
                    case "78427":
                        let made = SecondReducedRun.behindAnEquation(seed)
                        (model, optimum, allowance) = (made.0, made.1, 1e-12 * abs(made.1))
                    case "58531":
                        let made = SecondReducedRun.pinned(seed)
                        (model, optimum, allowance) = (made.0, made.1, 1e-12 * abs(made.1))
                    default:
                        let made = OnePointThroughPrimalNodes.behindAForcingRow(seed)
                        (model, optimum, allowance) = (made.model, made.optimum, 1e-12 * made.model.xl[2])
                    }
                    for presolve in [MILPPresolve.reduce, .boundsOnly] {
                        let answer = await Support.search(model, presolve: presolve, primal: primal)
                        let near = abs(answer.objective - optimum) <= allowance
                        let key = "\(presolve == .reduce ? "reduce" : "default") \(answer.status) \(near ? "right" : "off") \(answer.miss <= 1 ? "" : "refused")"
                        words[key, default: 0] += 1
                        lists[key, default: []].append(seed)
                    }
                }
                for (key, count) in words.sorted(by: { $0.key < $1.key }) {
                    print("@@S \(kind) \(primal ? "primal" : "dual") \(key): \(count) \(count <= 40 ? "\(lists[key]!)" : "")")
                }
            }
        }
    }
}
