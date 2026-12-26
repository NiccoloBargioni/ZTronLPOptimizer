
// PROBE-BEGIN (scratch of the owed UNB-01 work; removed before the kit)
@Suite struct ReviewUNB01OwedProbe {
    @Test func probe() async throws {
        let lp = groupStep3Model
        let old = groupDense(
            c: [-1, 0], rows: [[2, -2]], rl: [1], ru: [1], xl: [0, 0], xu: [inf, inf], integer: [0, 1])
        let withoutM3 = Presolve.Options.Rules.all.subtracting(.integerRows)
        let p = try await Simplex(.primal).solve(lp.relaxed())
        let d = try await Simplex(.dual).solve(lp.relaxed())
        print("PROBE relaxation: primal \(p.status) ray \(String(describing: p.primalRay)); dual \(d.status)")
        for mode in [MILPPresolve.boundsOnly, .reduce] {
            let pre = BranchAndBound().rootPresolve(lp, tolerances: Simplex(.primal).searchTolerances, as: mode)
            print("PROBE presolve \(mode): \(pre.outcome) n \(pre.reduced.n) m \(pre.reduced.m) rl \(pre.reduced.rl) ru \(pre.reduced.ru) xl \(pre.reduced.xl) xu \(pre.reduced.xu)")
            let preOld = BranchAndBound().rootPresolve(old, tolerances: Simplex(.primal).searchTolerances, as: mode)
            print("PROBE presolve old \(mode): \(preOld.outcome)")
        }
        var points = 0
        for x in 0...300 {
            for y in 0...300 {
                let s = 1 - 2 * Double(x) + 2 * Double(y)
                if s >= 0 && s <= 0.5 { points += 1 }
            }
        }
        print("PROBE integer points with x, y in 0...300: \(points)")
        for (name, model, rules) in [("new", lp, Presolve.Options.Rules.all), ("old without M3", old, withoutM3), ("old", old, .all)] {
            for mode in [0, 1] {
                for deterministic in [true, false] {
                    let r = try await groupInnerSearch(model, mode: mode, nodeLimit: 1000, deterministic: deterministic, presolveRules: rules)
                    print("PROBE inner \(name) mode \(mode) deterministic \(deterministic): \(r.status) nodes \(r.nodes) point \(String(describing: r.point))")
                }
            }
        }
        let long = try await groupInnerSearch(lp, mode: 0, nodeLimit: 20000, deterministic: true)
        print("PROBE inner new 20000: \(long.status) nodes \(long.nodes)")
        let a = try await BranchAndBound(nodeLimit: 1000).solve(lp)
        print("PROBE outer 1000: \(a.status) \(a.warnings) nodes \(a.nodesProcessed)")
        let aOld = try await BranchAndBound(nodeLimit: 1000, presolveRules: withoutM3).solve(old)
        print("PROBE outer old without M3 1000: \(aOld.status) \(aOld.warnings) nodes \(aOld.nodesProcessed)")
        let aOldDefault = try await BranchAndBound(nodeLimit: 1000).solve(old)
        print("PROBE outer old default 1000: \(aOldDefault.status) \(aOldDefault.warnings) nodes \(aOldDefault.nodesProcessed)")
        for limit in [0, 1] {
            let b = try await BranchAndBound(nodeLimit: limit).solve(lp)
            print("PROBE outer limit \(limit): \(b.status) \(b.warnings)")
        }
        let reduce = try await BranchAndBound(presolve: .reduce, nodeLimit: 100, deterministic: true).solve(lp)
        print("PROBE outer reduce: \(reduce.status) \(reduce.warnings)")
        let log = GroupEventLog()
        var context = SolveContext()
        context.timeLimit = 0.3
        context.progress = { log.add($0) }
        let started = Deadline.now
        let c = try await BranchAndBound().solve(lp, context: context)
        print("PROBE time 0.3: \(c.status) \(c.warnings) seconds \(secondsSince(started)) events \(log.all()) nodes \(c.nodesProcessed) it \(c.lpIterations) inc \(c.incumbents)")
    }
}
// PROBE-END
