p='Tests/ZTronLPBranchAndBoundTests/FeasibilityJumpTests.swift'
s=open(p).read()
marker="}\n\n// MARK: - Settled findings\n"
assert s.count(marker)==1
test='''
    /// 200 instances; 40 in a debug build.
    private var admittedInstanceCount: Int {
        #if DEBUG
        return 40
        #else
        return 200
        #endif
    }

    @Test func returnedPointsAreAdmitted() async {
        let feasibility = Tolerances.default.primalFeasibility
        let count = admittedInstanceCount
        // 150 of 200, 30 of 40.
        let needed = count * 3 / 4
        var returned = 0
        var improved = 0
        var several = 0
        for k in 0..<count {
            // Feasible at 0, the default start: pure and mixed, binary and general integer
            // columns, integral and fractional data.
            let lp = InstanceGenerator.randomMILP(
                rows: 4 + k % 9, columns: 8 + k % 23, seed: UInt64(k) + 1, integerFraction: k % 3 == 0 ? 0.6 : 1,
                upper: 1 + k % 4, integralData: k % 5 != 0)
            var gate = WorkGate(deadline: .none)
            let list = await FeasibilityJump.search(lp: lp, seed: UInt64(k), effort: 0.2, gate: &gate)
            for (place, found) in list.enumerated() {
                let label = "instance \\(k), candidate \\(place)"
                #expect(IncumbentRule.admits(found.values, on: lp, feasibility: feasibility), "\\(label) is not admitted")
                let direct = lp.internalObjective(at: found.values) - lp.c0
                #expect(abs(found.objective - direct) <= 1e-9 * max(1, abs(direct)), "\\(label): the objective is \\(found.objective), at the point \\(direct)")
                if place > 0 {
                    #expect(list[place - 1].objective < found.objective, "\\(label): \\(found.objective) comes after \\(list[place - 1].objective)")
                }
            }
            if !list.isEmpty { returned += 1 }
            // Every cost is below 0, so a point other than the start is better than it.
            if let best = list.first, best.objective < 0 { improved += 1 }
            if list.count > 1 { several += 1 }
        }
        #expect(returned >= needed, "a point was returned on \\(returned) of \\(count) instances")
        #expect(improved >= needed, "the best point is better than the start on \\(improved) of \\(count) instances")
        #expect(several >= needed, "more than one point was returned on \\(several) of \\(count) instances")

        // A point the run holds and the rule refuses is not returned. 0.001·x ≤ 0.001 − 5e-8
        // with x in {0, …, 5} and the cost −1: at x = 1 the row is 5e-8 over its side, which
        // is within the feasibility tolerance, so the run keeps the point; the rule measures
        // the row in its own units, where that is 5e-5 over, and refuses it.
        let strict = denseMIP(
            c: [-1], rows: [[0.001]], rl: [-.infinity], ru: [0.001 - 5e-8], xl: [0], xu: [5], integer: [0])
        var byHand = FeasibilityJump(lp: strict, tolerances: .default, seed: 3, run: 0)
        var own = WorkGate(deadline: .none)
        await byHand.run(budget: FeasibilityJump.budget(lp: strict, effort: 0.01), gate: &own)
        #expect(byHand.candidates.map(\\.values) == [[0], [1]], "the run kept \\(byHand.candidates.map(\\.values))")
        #expect(IncumbentRule.admits([0], on: strict, feasibility: feasibility) && !IncumbentRule.admits([1], on: strict, feasibility: feasibility))
        var gate = WorkGate(deadline: .none)
        let kept = await FeasibilityJump.search(lp: strict, seed: 3, effort: 0.01, gate: &gate)
        #expect(kept == [FeasibilityJump.Candidate(values: [0], objective: 0)], "the search returned \\(kept)")
    }
'''
s=s.replace(marker, test+marker,1)
open(p,'w').write(s)
